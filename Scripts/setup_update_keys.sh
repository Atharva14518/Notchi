#!/bin/bash
set -euo pipefail
umask 077
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NOTCHI_TOOLS_ONLY=YES "$ROOT/Scripts/bootstrap_release_tools.sh"
# generate_keys stores the private Ed25519 key in the login Keychain. Re-running
# displays the existing public key, rather than rotating a shipped identity.
"$ROOT/.release-tools/Sparkle/bin/generate_keys" --account com.notchi.Notchi
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
"$ROOT/.release-tools/Sparkle/bin/generate_keys" --account com.notchi.Notchi -p > "$tmp"
python3 - "$tmp" "$ROOT/Release/UpdatePublicKey.txt" <<'PYKEY'
import sys,pathlib,base64
key=pathlib.Path(sys.argv[1]).read_text().strip()
assert len(base64.b64decode(key,validate=True))==32
out=pathlib.Path(sys.argv[2])
if out.exists() and out.read_text().strip()!=key: raise SystemExit('Key differs from shipped public key. Restore your original key.')
out.write_text(key+'\n')
PYKEY
echo 'Public key saved to Release/UpdatePublicKey.txt (safe to commit).'
echo 'Back up privately: .release-tools/Sparkle/bin/generate_keys --account com.notchi.Notchi -x /secure/offline/notchi-eddsa.key'
