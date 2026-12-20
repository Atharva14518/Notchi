#!/bin/bash
# Universal release, stable signing, styled installer, signed appcast. No publishing.
set -euo pipefail
umask 022
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ ! -f "$ROOT/Release/local.conf" ] || source "$ROOT/Release/local.conf"
source "$ROOT/Release/release.conf"
case "$SIGNING_MODE" in selfsigned|developerid) ;; *) echo 'SIGNING_MODE must be selfsigned or developerid' >&2; exit 1;; esac
[[ "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$ ]] || { echo 'Use a semantic APP_VERSION, optionally with a prerelease suffix' >&2; exit 1; }
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || { echo 'BUILD_NUMBER must be a positive integer' >&2; exit 1; }
"$ROOT/Scripts/bootstrap_release_tools.sh"
[ -f "$ROOT/Release/UpdatePublicKey.txt" ] || { echo 'Run Scripts/setup_update_keys.sh first.' >&2; exit 1; }
PUBLIC_KEY="$(tr -d '\n\r ' < "$ROOT/Release/UpdatePublicKey.txt")"
OUT="$ROOT/dist/v$APP_VERSION-$BUILD_NUMBER"
[ ! -e "$OUT" ] || { echo 'Release output exists. Use a new version/build; never overwrite a published artifact.' >&2; exit 1; }
mkdir -p "$OUT/updates" "$OUT/staging"
if [ "$SIGNING_MODE" = selfsigned ]; then
  [ -f "$ROOT/Release/SelfSignedFingerprint.txt" ] || { echo 'Run Scripts/create_signing_identity.sh first.' >&2; exit 1; }
  IDENTITY="$(tr -d '\n\r ' < "$ROOT/Release/SelfSignedFingerprint.txt")"
else
  [ -n "$DEVELOPER_ID_IDENTITY" ] || { echo 'Set DEVELOPER_ID_IDENTITY.' >&2; exit 1; }
  IDENTITY="$DEVELOPER_ID_IDENTITY"
fi
# Read only .conf files owned by you; never put secrets in the tracked config.
python3 "$ROOT/Scripts/generate_project.py"
xcodebuild -project "$ROOT/Notchi.xcodeproj" -scheme Notchi -configuration Release \
  -derivedDataPath "$ROOT/build/release" -clonedSourcePackagesDirPath "$ROOT/build/SourcePackages" \
  -destination 'generic/platform=macOS' 'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
  MACOSX_DEPLOYMENT_TARGET=14.0 CODE_SIGNING_ALLOWED=NO \
  MARKETING_VERSION="${APP_VERSION%%-*}" NOTCHI_RELEASE_VERSION="$APP_VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" build > "$OUT/build.log" 2>&1
APP="$OUT/staging/Notchi.app"
ditto "$ROOT/build/release/Build/Products/Release/Notchi.app" "$APP"
# Insert public runtime configuration before signing, so no signed bytes change.
python3 - "$APP/Contents/Info.plist" "$UPDATE_FEED_URL" "$PUBLIC_KEY" "$SENTRY_DSN" <<'PY'
import sys, plistlib, base64, urllib.parse
path,feed,key,dsn=sys.argv[1:]
assert urllib.parse.urlparse(feed).scheme=='https' and len(base64.b64decode(key,validate=True))==32
if dsn: assert urllib.parse.urlparse(dsn).scheme=='https'
with open(path,'rb') as f: info=plistlib.load(f)
info.update(SUFeedURL=feed,SUPublicEDKey=key,SUEnableAutomaticChecks=False,
            SUAutomaticallyUpdate=False,SUEnableInstallerLauncherService=True,NotchiSentryDSN=dsn)
with open(path,'wb') as f: plistlib.dump(info,f)
PY
ARGS=(--identity "$IDENTITY" --mode "$SIGNING_MODE")
[ "$SIGNING_MODE" != selfsigned ] || ARGS+=(--fingerprint "$IDENTITY")
python3 "$ROOT/Scripts/sign_release.py" "$APP" "${ARGS[@]}"
if [ "$SIGNING_MODE" = developerid ]; then
  ditto -c -k --keepParent "$APP" "$OUT/notarization.zip"
  xcrun notarytool submit "$OUT/notarization.zip" --keychain-profile "$NOTARY_PROFILE" --wait > "$OUT/notary-app.log"
  xcrun stapler staple "$APP"
  spctl --assess --type execute --verbose=2 "$APP"
fi
cp "$ROOT/Release/If macOS blocks it.txt" "$OUT/staging/If macOS blocks it.txt"
xcrun swift "$ROOT/Scripts/MakeDMGBackground.swift" "$OUT/background.png"
DMG="$OUT/updates/Notchi-$APP_VERSION.dmg"
"$ROOT/.release-tools/create-dmg/create-dmg" --volname "Notchi $APP_VERSION" \
  --window-pos 180 120 --window-size 640 520 --icon-size 112 --text-size 14 \
  --background "$OUT/background.png" --icon Notchi.app 160 170 --hide-extension Notchi.app \
  --app-drop-link 480 170 --icon 'If macOS blocks it.txt' 320 320 "$DMG" "$OUT/staging" > "$OUT/dmg.log" 2>&1
if [ "$SIGNING_MODE" = developerid ]; then
  codesign --force --sign "$IDENTITY" --timestamp "$DMG"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait > "$OUT/notary-dmg.log"
  xcrun stapler staple "$DMG"
fi
# A pinned external private-key file may be supplied in offline CI. By default
# the official tool reads the dedicated EdDSA item from the login Keychain.
KEY_ARGS=(--account com.notchi.Notchi)
[ -z "${SPARKLE_PRIVATE_KEY_FILE:-}" ] || KEY_ARGS+=(--ed-key-file "$SPARKLE_PRIVATE_KEY_FILE")
"$ROOT/.release-tools/Sparkle/bin/generate_appcast" "${KEY_ARGS[@]}" \
  --download-url-prefix "$RELEASE_DOWNLOAD_PREFIX/" "$OUT/updates" > "$OUT/appcast.log" 2>&1
python3 "$ROOT/Scripts/update_appcast_metadata.py" "$APP" "$OUT/updates/appcast.xml" "$DMG"
python3 "$ROOT/Scripts/verify_release.py" "$APP" "$DMG" "$OUT/updates/appcast.xml"
(cd "$OUT/updates" && shasum -a 256 Notchi-*.dmg appcast.xml > SHA256SUMS)
ditto "$ROOT/build/release/Build/Products/Release/Notchi.app.dSYM" "$OUT/Notchi.app.dSYM"
codesign -d -r- "$APP" > "$OUT/designated-requirement.txt" 2>&1
echo "Release built and verified: $OUT"
echo 'Not published. Follow HOW_TO_SHIP.md and MANUAL_QA.md before uploading.'
