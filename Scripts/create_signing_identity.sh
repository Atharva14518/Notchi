#!/bin/bash
# One-time setup. Never regenerate the identity when a release is rebuilt.
set -euo pipefail
umask 077
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/Release/release.conf"
SECRETS="$ROOT/.release-secrets"
mkdir -p "$SECRETS"
CERT="$SECRETS/notchi-signing.crt"
KEY="$SECRETS/notchi-signing.key"
PIN="$ROOT/Release/SelfSignedFingerprint.txt"
if [ -e "$PIN" ] && [ ! -f "$CERT" ]; then
  echo 'Identity already pinned. Restore the backed-up certificate and private key; do not generate a replacement.' >&2
  exit 1
fi
if [ ! -f "$CERT" ]; then
  [ ! -e "$KEY" ] || { echo 'Partial identity exists. Restore or inspect it before proceeding.' >&2; exit 1; }
  /usr/bin/openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 7300 \
    -keyout "$KEY" -out "$CERT" -subj "/CN=$SELF_SIGNED_NAME/O=Notchi" \
    -config "$ROOT/Release/certificate.cnf" -extensions signing >/dev/null 2>&1
fi
FINGERPRINT="$(/usr/bin/openssl x509 -in "$CERT" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d ':')"
if [ -e "$PIN" ] && [ "$(tr -d '\n' < "$PIN")" != "$FINGERPRINT" ]; then
  echo 'Certificate does not match the pinned release identity.' >&2; exit 1
fi
printf '%s\n' "$FINGERPRINT" > "$PIN"
if security find-identity -v -p codesigning | /usr/bin/grep -q "$FINGERPRINT"; then
  echo 'Existing stable release identity is ready.'; exit 0
fi
KEYCHAIN="$(security default-keychain -d user | tr -d ' "')"
# Explicitly grant only codesign automatic private-key access. Keychain may ask
# for your login password; never put it in this script or the repository.
security import "$KEY" -k "$KEYCHAIN" -T /usr/bin/codesign >/dev/null
security import "$CERT" -k "$KEYCHAIN" >/dev/null
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$CERT"
echo 'Stable local release identity installed. Back up the key before shipping.'
