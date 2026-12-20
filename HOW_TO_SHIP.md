# How to ship Notchi v1.0 without paid Apple membership

## What this can and cannot provide

A self-signed certificate gives releases a consistent designated requirement. It
is **not Developer ID**, Apple notarization, or a Gatekeeper bypass. Users must
approve a trusted downloaded app using Open Anyway. Stable signing and a fixed
bundle ID/path are necessary for permission continuity, but macOS TCC controls
Accessibility: verify a real upgrade on each supported OS, never promise a grant.
The first switch from the existing ad-hoc builds will usually need reapproval.
See [Apple’s designated requirement explanation](https://developer.apple.com/library/archive/technotes/tn2206/).
Switching later to Developer ID also changes the designated requirement; plan
permission guidance and test that transition.

The app targets macOS 14.0 with arm64 + x86_64. Launch Services enforces
LSMinimumSystemVersion before execution on older Macs. An in-process friendly
launch check is defensive only: SwiftUI/framework loading may prevent any code
running on older OSes. The installer help includes the requirement. The app
cannot display a first-run screen while Gatekeeper itself is blocking launch.

## 1. Prerequisites

- macOS 14+, full Xcode 26.1.1 (the tested toolchain) or a compatible newer Xcode; app
  source remains Swift 5 mode with Swift 5.9-compatible syntax. Older compilers
  have not been validated against the pinned SDK binaries, Command Line Tools selected, Python 3, network access.
- GitHub repository Atharva14518/Notchi, and `gh auth login` with permission to
  create releases. SSH Git access alone does NOT authenticate the GitHub API.
- A separate QA user account and available physical/virtual test machines.
- No Homebrew install required: the bootstrap script downloads official pinned
  Sparkle 2.10.0 (verified archive checksum) and create-dmg 1.3.0 (verified source
  checksum), into ignored `.release-tools`. The bootstrap prepares local binary Swift packages from the official verified
  Sparkle 2.10.0 distribution and Sentry 9.30.2 static artifact; no unused SDK
  variants are downloaded. Generated frameworks are ignored, not committed.
- create-dmg uses Finder to lay out the image. A logged-in graphical session may
  show a Finder automation prompt. Do not disable that step or fake a styled DMG.

Fresh checkout, before opening the Xcode project:

```
Scripts/bootstrap_release_tools.sh
python3 Scripts/generate_project.py
```

The bootstrap may take time on slow networks. It verifies complete SHA-256
checksums before extraction; range downloads only affect speed, not verification.

## 2. Create your permanent signing identity ONCE

```
Scripts/create_signing_identity.sh
```

This generates a 3072-bit RSA code-signing key/certificate (20 years), stores local
files with mode 0600 under ignored `.release-secrets`, imports into the user's
default Keychain, and trusts that specific certificate for **code signing only**
on the build Mac. It never installs a system-wide root or tells users to trust a
certificate. Keychain may ask for your password during the one-time setup; use its secure
prompt. Release signing imports only this existing PEM key/certificate into a
random-password temporary keychain, enables Apple signing-tool access on that
isolated keychain, signs, and deletes it in a finally block. The random password
is never printed or persisted. Login Keychain ACLs are not modified by releases.
The public SHA-1 certificate fingerprint (not the signature algorithm, which is
SHA-256) goes in `Release/SelfSignedFingerprint.txt`; commit it. Setup refuses to
silently regenerate if that pin exists but local key material is lost.

Self-signed builds enable Hardened Runtime. Only the main app disables Library
Validation, because a non-Apple certificate has no Apple Team ID and Sparkle and Sentry are
loaded frameworks. No JIT, unsigned executable-memory or debugger entitlements
are added. Helpers retain their own existing entitlements and runtime protection.
Developer ID mode uses normal library validation.

### Back up before shipping

Use an encrypted offline volume/password manager. Do not commit keys or upload
backups as release assets. Export this app's identity only (not every Keychain key):

```
/usr/bin/openssl pkcs12 -export \
  -inkey .release-secrets/notchi-signing.key \
  -in .release-secrets/notchi-signing.crt \
  -out /Volumes/YOUR_ENCRYPTED_BACKUP/Notchi-signing.p12
```

OpenSSL prompts for a strong backup password. Also back up the CRT, private KEY,
public fingerprint, release config and the EdDSA key below. To restore, recover
CRT/KEY into `.release-secrets` (chmod 600), keep the existing public pin, then run
the setup script. Alternatively import the password-protected P12 in Keychain
Access and ensure its fingerprint matches the tracked pin. Do not rotate a lost
certificate casually: that changes app identity and can require AX reapproval.

## 3. Create Sparkle update keys ONCE

```
Scripts/setup_update_keys.sh
```

The official `generate_keys` creates/reuses a private Ed25519 key in your login
Keychain. The setup script writes ONLY its public base64 key to `Release/UpdatePublicKey.txt`.
Commit this public file with the fingerprint. Privately export the update key:

```
.release-tools/Sparkle/bin/generate_keys --account com.notchi.Notchi -x /Volumes/YOUR_ENCRYPTED_BACKUP/notchi-eddsa.key
```

Restore on another Mac with `generate_keys --account com.notchi.Notchi -f /secure/path/notchi-eddsa.key`.
For isolated CI, set `SPARKLE_PRIVATE_KEY_FILE` to a secret-mounted exported key.
Never pass the private key itself in arguments, logs, Git or public CI artifacts.
Losing the EdDSA key on a self-signed release can strand its update channel.

## 4. Configure

`Release/release.conf` is the public source of defaults:

```
SIGNING_MODE=${SIGNING_MODE:-selfsigned}
```

Only switch this variable to `developerid` when you join Apple's paid program.
Other settings are credentials/metadata, not code changes. Overrides can be shell
environment variables or ignored `Release/local.conf` (shell syntax; trusted local
file). Set version/build monotonically; never replace bytes at a published URL.

- APP_VERSION=1.0.0-rc1, BUILD_NUMBER=7 (higher integer for each later build).
- APP_VERSION is the release label (including prerelease suffixes). The project generator reads these defaults. Standard CFBundleShortVersionString stays numeric; NotchiReleaseVersion, About and the appcast display the full label. Sparkle orders updates by the increasing BUILD_NUMBER.
- UPDATE_FEED_URL defaults to GitHub `/releases/latest/download/appcast.xml`.
- RELEASE_DOWNLOAD_PREFIX defaults to GitHub `/releases/download/v$APP_VERSION`.
- SENTRY_DSN optional HTTPS ingestion identifier. No project/DSN is fabricated;
  leave empty to make the opt-in control visibly unavailable. It is a public
  ingestion key, not a Sentry management/auth token. Set project-side quotas/rate
  limits in the free tier. No client source change is needed when configured.
- Developer ID only: DEVELOPER_ID_IDENTITY and NOTARY_PROFILE (Keychain profile).

Update checking is off by default, enabled by a Settings → About toggle. No
silent auto-install. The release injects public feed/key into Info.plist before
signing. Sparkle verifies update archives with EdDSA independently of Gatekeeper.
Debug builds without those keys show a clear unconfigured message.

## 5. Build and package

```
APP_VERSION=1.0.0-rc1 BUILD_NUMBER=7 Scripts/release.sh
```

Output: `dist/v1.0.0-rc1-7/updates/Notchi-1.0.0-rc1.dmg`, `appcast.xml`, `SHA256SUMS`, plus
private local build/signing logs, signed staged app and dSYM. Release output is
ignored. It is never overwritten; choose a new build or inspect/remove only your
own unpublished failed output before retrying. The pipeline:

1. Regenerates Xcode project; resolves pinned packages; builds Release universal
   at minimum 14.0, with Xcode automatic signing disabled for this export only.
2. Copies the app; inserts public configuration before signing. Validates LGPL
   FFmpeg build flags in the existing build phase.
3. Signs every Mach-O and nested bundle inside out, including FFmpeg, ffprobe,
   Sparkle's updater/installer/XPC services/framework; signs the outer app last.
   Never uses `--deep` to sign. Uses strict/deep verification afterwards.
4. Developer ID only: notarytool submit/wait, staple app, assess with spctl.
5. Draws a clean paper/ink arrow background (Finder labels stay readable), creates the styled DMG with Applications
   shortcut and “If macOS blocks it” instructions including the xattr alternative.
6. Developer ID only: signs/notarizes/staples the DMG too.
7. Official generate_appcast mounts the archive, reads version/minimum OS,
   signs with EdDSA and generates appcast.xml. The metadata helper sets its full
   release display label and numeric build from the app. Validation checks both engine slices,
   app slices, minimum OS, signatures, archive integrity and appcast metadata.

**No paid account:** Gatekeeper rejection from `spctl` is expected. Do not claim
notarized status or mark that gate as passing. Users should only run the quarantine
removal command after deciding the GitHub download is trustworthy.

## 6. Test before publishing

Run the full suite:

```
xcodebuild -project Notchi.xcodeproj -scheme Notchi -configuration Debug \
  -derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages \
  -destination 'platform=macOS' test
```

Follow every applicable box in `MANUAL_QA.md`. Test the exact archived app from a
fresh downloaded, quarantined DMG. Check permission continuity between two stable
signed test builds. Compare designated requirements with `codesign -d -r-`.
Back up older public appcasts before generating a replacement. Test-feed URLs
must be HTTPS and must match the archive URL; do not publish QA versions as latest.
Never test crashes/disk exhaustion on valuable originals or the production user.

Generate the compression table and verify the files actually inside the candidate
DMG (the verifier mounts read-only and ejects in cleanup):

```
Scripts/benchmark_compression.sh
python3 Scripts/verify_mounted_dmg.py \
  dist/v1.0.0-rc1-7/updates/Notchi-1.0.0-rc1.dmg --version 1.0.0-rc1 --build 7
```

Record the results and checksum in `RELEASE_VALIDATION.md`. RC1 is local review
only; do not publish it or mark it latest without a separate release decision.

## 7. Profile; keep the release draft if targets fail

```
Scripts/profile_release.sh /path/to/installed/Notchi.app
```

Attach to a settled collapsed app without active operations. The script captures
Time Profiler and Leaks traces and process metrics privately. Inspect Allocations
across repeated cycles in Instruments too. Hardened shipping builds can deny
Leaks task-port access. Make a separate local copy with:

```
Scripts/make_profile_copy.sh /path/to/signed/Notchi.app
```

Quit the shipping instance normally, open the printed profiling path, and attach
Instruments there. This copy is tagged NotchiProfilingBuild and adds
get-task-allow. Never package it: verify_release.py rejects the tag and debugger
entitlement. The release script never enables them. Restore the normal app after
profiling. Measure final idle targets on the shipping app, without Instruments
or a Settings/onboarding window open. Target <1% one-core average CPU and
<80 MiB physical footprint (record RSS separately); frameworks/OS/caches vary.
Do not infer a target passed from a successful build or claim all leaks fixed
from an idle trace. See RELEASE_VALIDATION.md for actual observations from this
workstation and outstanding gates.

## 8. Publish GitHub assets (manual final step)

```
gh auth login
QA_APPROVED=YES APP_VERSION=1.0.0-rc1 BUILD_NUMBER=7 Scripts/publish_release.sh
```

This creates a **draft**, not a live latest release. Review the draft, release
notes, signatures/checksums, tests and known limitations. Then publish it in
GitHub and mark it latest. Verify public HTTPS requests to the exact feed and
versioned DMG. The `/latest/download/appcast.xml` URL must resolve to the XML,
not HTML. Keep old versioned downloads available. Publish a complete appcast
whenever making a release latest, and do not use the mutable latest URL for DMGs.
Appcast signing authenticity is in each archive's EdDSA signature; use HTTPS.
No hosting resource or billable cloud service is created by the build.

For R2 instead, set the two public HTTPS URL settings, upload immutable DMGs and
atomically replace the XML after the archive is reachable. Public hosting for
release assets is independent from the private Get link backend; don't expose
that backend's private R2 bucket.

## 9. Later: Developer ID without code changes

Install your Developer ID Application identity. Create a notarytool Keychain
profile using the interactive setup (or Apple API credentials in CI secret
storage), then configure:

```
SIGNING_MODE=developerid
DEVELOPER_ID_IDENTITY='Developer ID Application: Your Name (TEAMID)'
NOTARY_PROFILE=Notchi-notary
```

Run the same release script. Keep the SAME EdDSA key, bundle ID, feed and app path.
Test the signing transition: stable self-signed TCC identity and Apple Team ID
identity differ. No script can guarantee Accessibility stays approved across it.
Upload dSYMs to your own Sentry project using a separately stored auth token if
needed; the app only has the ingestion DSN. Do not upload build-machine paths in
public debug/source artifacts.

## Privacy and feedback

Crash reporting defaults off, starts only with consent+DSN, and closes on opt-out.
The beforeSend allowlist rebuilds crash events with UUIDs/addresses and fixed
labels; it excludes filenames, paths, messages/reasons, thread names, variables,
registers, request data, breadcrumbs, screenshots, OCR or attachments. Automatic
tracing, networking breadcrumbs, swizzling and MetricKit collection are disabled.
Validate the actual raw envelope with a test project before enabling shipping
crash collection; unit tests cover the redaction boundary, not every SDK path.

Feedback opens a GitHub issue draft for user review. Version/OS are included;
fixed-code in-memory session log is included only after the user ticks the box.
Nothing is auto-posted. Preview shows the exact diagnostic portion. No arbitrary
NSError descriptions or user file data enter that support log. GitHub issues
are public: users should review the draft before adding their own details.


## Upstream references

- [Sparkle setup and EdDSA keys](https://sparkle-project.org/documentation/)
- [Sparkle helper signing](https://sparkle-project.org/documentation/sandboxing/)
- [create-dmg official options](https://github.com/create-dmg/create-dmg/tree/v1.3.0)
- [Sentry Cocoa pinned source and license](https://github.com/getsentry/sentry-cocoa/tree/9.30.2)
