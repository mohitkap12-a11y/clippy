#!/usr/bin/env bash
# Builds Clippy.app and Clippy.dmg (universal: Apple silicon + Intel).
#
# Optional environment (same names as the MacPeek repo's secrets):
#   SIGN_IDENTITY           "Developer ID Application: Your Name (TEAMID)" (secret DEVELOPER_ID_IDENTITY)
#   NOTARY_API_KEY_PATH     path to the App Store Connect API key .p8 (decoded NOTARY_API_KEY_P8_BASE64)
#   NOTARY_API_KEY_ID       its key ID
#   NOTARY_API_ISSUER_ID    its issuer ID
#   SPARKLE_PUBLIC_ED_KEY   EdDSA public key baked into the app for auto-updates
#   SPARKLE_ED_PRIVATE_KEY  EdDSA private key; when set, also writes build/appcast.xml
# Without SIGN_IDENTITY the app is ad-hoc signed (fine for local use).
# Without SPARKLE_PUBLIC_ED_KEY the app's updater stays switched off.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
OUT=build
APP="$OUT/Clippy.app"

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# ARCHS: "arm64 x86_64" (universal, default) or "arm64" for a faster local build.
ARCHS="${ARCHS:-arm64 x86_64}"
ARCH_FLAGS=()
for a in $ARCHS; do ARCH_FLAGS+=(--arch "$a"); done

echo "==> Compiling ($ARCHS)"
swift build -c release "${ARCH_FLAGS[@]}"
# Ask SwiftPM where it put the binary: the folder differs between Xcode
# versions (.build/apple/Products/Release, .build/out/..., and others).
BIN_DIR=$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)
BIN="$BIN_DIR/Clippy"
if [[ ! -f "$BIN" ]]; then
  BIN=$(find .build -type f -name Clippy -perm -u+x -path "*[Rr]elease*" -not -path "*.dSYM*" -print0 \
        | xargs -0 ls -t 2>/dev/null | head -1 || true)
fi
[[ -f "$BIN" ]] || { echo "error: compiled Clippy binary not found (looked in $BIN_DIR)"; exit 1; }
echo "    binary: $BIN"
lipo -info "$BIN"
cp "$BIN" "$APP/Contents/MacOS/Clippy"

echo "==> Sparkle.framework"
SPARKLE_FW=$(find .build -type d -path "*macos-arm64_x86_64/Sparkle.framework" -not -path "*/Contents/*" | head -1)
[[ -d "$SPARKLE_FW" ]] || { echo "error: Sparkle.framework not found under .build (run: swift package resolve)"; exit 1; }
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE_FW" "$APP/Contents/Frameworks/Sparkle.framework"
if ! otool -l "$APP/Contents/MacOS/Clippy" | grep -q "@executable_path/../Frameworks"; then
  install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/Clippy"
fi
SPARKLE_BIN=$(dirname "$(find .build -type f -name sign_update | head -1)")

echo "==> Info.plist"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" \
    -e "s|__SPARKLE_PUBLIC_KEY__|${SPARKLE_PUBLIC_ED_KEY:-}|" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp CHANGELOG.md "$APP/Contents/Resources/CHANGELOG.md"   # Settings → Updates → What's New
cp -R Resources/Support "$APP/Contents/Resources/Support"   # Settings → Support

echo "==> Icon"
ICONSET="$OUT/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> Signing"
FW="$APP/Contents/Frameworks/Sparkle.framework"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  # Inside-out, as Sparkle's docs describe for Developer ID apps.
  SIGN=(codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY")
  "${SIGN[@]}" "$FW/Versions/B/XPCServices/Installer.xpc"
  "${SIGN[@]}" --preserve-metadata=entitlements "$FW/Versions/B/XPCServices/Downloader.xpc"
  "${SIGN[@]}" "$FW/Versions/B/Autoupdate"
  "${SIGN[@]}" "$FW/Versions/B/Updater.app"
  "${SIGN[@]}" "$FW"
  "${SIGN[@]}" --entitlements Resources/Clippy.entitlements "$APP"
else
  echo "    SIGN_IDENTITY not set: ad-hoc signing"
  codesign --force --deep --sign - "$APP"
fi
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> DMG"
STAGE="$OUT/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Clippy" -srcfolder "$STAGE" -ov -format UDZO "$OUT/Clippy.dmg" >/dev/null
hdiutil verify "$OUT/Clippy.dmg" >/dev/null && echo "    DMG verified"

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$OUT/Clippy.dmg"
fi

if [[ -n "${SIGN_IDENTITY:-}" && -n "${NOTARY_API_KEY_PATH:-}" && -n "${NOTARY_API_KEY_ID:-}" && -n "${NOTARY_API_ISSUER_ID:-}" ]]; then
  echo "==> Notarizing"
  xcrun notarytool submit "$OUT/Clippy.dmg" \
    --key "$NOTARY_API_KEY_PATH" --key-id "$NOTARY_API_KEY_ID" --issuer "$NOTARY_API_ISSUER_ID" --wait
  xcrun stapler staple "$OUT/Clippy.dmg"
  xcrun stapler validate "$OUT/Clippy.dmg"
else
  echo "    Notarization skipped (credentials not set)"
fi

if [[ -n "${SPARKLE_ED_PRIVATE_KEY:-}" ]]; then
  echo "==> Appcast"
  # Prints: sparkle:edSignature="..." length="..."; the key goes in on stdin.
  SIG_ATTRS=$(printf '%s' "$SPARKLE_ED_PRIVATE_KEY" | "$SPARKLE_BIN/sign_update" --ed-key-file - "$OUT/Clippy.dmg")
  [[ -n "$SIG_ATTRS" ]] || { echo "error: sign_update produced no signature"; exit 1; }
  DOWNLOAD_URL="${DOWNLOAD_URL:-https://mohitkap12-a11y.github.io/clippy/download/Clippy.dmg}"
  NOTES_HTML=$(./scripts/release-notes.sh "$VERSION" --html)
  PUB_DATE=$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")
  cat > "$OUT/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Clippy</title>
    <link>https://mohitkap12-a11y.github.io/clippy/appcast.xml</link>
    <item>
      <title>Clippy $VERSION</title>
      <pubDate>$PUB_DATE</pubDate>
      <sparkle:version>$BUILD_NUMBER</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <description><![CDATA[
$NOTES_HTML
      ]]></description>
      <enclosure url="$DOWNLOAD_URL" type="application/octet-stream" $SIG_ATTRS />
    </item>
  </channel>
</rss>
XML
  echo "    wrote $OUT/appcast.xml"
fi

echo "==> Done: $OUT/Clippy.dmg"
