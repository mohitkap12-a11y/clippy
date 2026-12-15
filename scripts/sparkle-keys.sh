#!/usr/bin/env bash
# Run once, on your Mac. Creates the EdDSA key pair Sparkle uses to sign
# updates, stores it in your login Keychain and prints what to paste into
# the repo's Actions secrets. Keep the private key safe: losing it means
# installed copies can no longer verify new updates.
set -euo pipefail
cd "$(dirname "$0")/.."

swift package resolve >/dev/null
BIN=$(dirname "$(find .build/artifacts -type f -name generate_keys | head -1)")

"$BIN/generate_keys" >/dev/null 2>&1 || true   # creates the key if missing
PUBLIC=$("$BIN/generate_keys" -p)
PRIVATE_FILE=$(mktemp)
trap 'rm -f "$PRIVATE_FILE"' EXIT
rm -f "$PRIVATE_FILE"
"$BIN/generate_keys" -x "$PRIVATE_FILE" >/dev/null

echo
echo "Add these two repository secrets (Settings > Secrets and variables > Actions):"
echo
echo "SPARKLE_PUBLIC_KEY:"
echo "$PUBLIC"
echo
echo "SPARKLE_PRIVATE_KEY:"
cat "$PRIVATE_FILE"; echo
echo
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  read -r -p "Set them now with the GitHub CLI? [y/N] " ok
  if [[ "$ok" == [yY] ]]; then
    printf '%s' "$PUBLIC" | gh secret set SPARKLE_PUBLIC_KEY
    gh secret set SPARKLE_PRIVATE_KEY < "$PRIVATE_FILE"
    echo "Done."
  fi
fi
