#!/usr/bin/env bash
# Only needed for a NEW key pair. Clippy can reuse MacPeek's: add the same
# SPARKLE_ED_PRIVATE_KEY secret and SPARKLE_PUBLIC_ED_KEY variable to this repo.
#
# Run on your Mac. Prints the EdDSA key pair Sparkle uses to sign updates
# (stored in your login Keychain). Keep the private key safe: losing it means
# installed copies can no longer verify new updates.
set -euo pipefail
cd "$(dirname "$0")/.."

swift package resolve >/dev/null
BIN=$(dirname "$(find .build -type f -name generate_keys | head -1)")

"$BIN/generate_keys" >/dev/null 2>&1 || true   # creates the key if missing
PUBLIC=$("$BIN/generate_keys" -p)
PRIVATE_FILE=$(mktemp)
trap 'rm -f "$PRIVATE_FILE"' EXIT
rm -f "$PRIVATE_FILE"
"$BIN/generate_keys" -x "$PRIVATE_FILE" >/dev/null

echo
echo "Repository VARIABLE SPARKLE_PUBLIC_ED_KEY:"
echo "$PUBLIC"
echo
echo "Repository SECRET SPARKLE_ED_PRIVATE_KEY:"
cat "$PRIVATE_FILE"; echo
echo
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  read -r -p "Set them now with the GitHub CLI? [y/N] " ok
  if [[ "$ok" == [yY] ]]; then
    gh variable set SPARKLE_PUBLIC_ED_KEY --body "$PUBLIC"
    gh secret set SPARKLE_ED_PRIVATE_KEY < "$PRIVATE_FILE"
    echo "Done."
  fi
fi
