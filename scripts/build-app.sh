#!/usr/bin/env bash
# Builds Clippy.app and Clippy.dmg (universal: Apple silicon + Intel).
#
# Optional environment, for a signed and notarized build:
#   SIGN_IDENTITY       "Developer ID Application: Your Name (TEAMID)"
#   APPLE_ID            Apple ID email used for notarization
#   APPLE_TEAM_ID       10-character team ID
#   APPLE_APP_PASSWORD  app-specific password from appleid.apple.com
#   SPARKLE_PUBLIC_KEY  EdDSA public key for auto-updates (scripts/sparkle-keys.sh)
#   SPARKLE_PRIVATE_KEY EdDSA private key; when set, also writes build/appcast.xml
# Without SIGN_IDENTITY the app is ad-hoc signed (fine for local use).
# Without SPARKLE_PUBLIC_KEY the app's updater stays switched off.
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
    -e "s|__SPARKLE_PUBLIC_KEY__|${SPARKLE_PUBLIC_KEY:-}|" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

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

if [[ -n "${SIGN_IDENTITY:-}" && -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" ]]; then
  echo "==> Notarizing"
  xcrun notarytool submit "$OUT/Clippy.dmg" \
    --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD" --wait
  xcrun stapler staple "$OUT/Clippy.dmg"
  xcrun stapler validate "$OUT/Clippy.dmg"
else
  echo "    Notarization skipped (credentials not set)"
fi

if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  echo "==> Appcast"
  KEYFILE=$(mktemp)
  trap 'rm -f "$KEYFILE"' EXIT
  printf '%s' "$SPARKLE_PRIVATE_KEY" > "$KEYFILE"
  # Prints: sparkle:edSignature="..." length="..."
  SIG_ATTRS=$("$SPARKLE_BIN/sign_update" --ed-key-file "$KEYFILE" "$OUT/Clippy.dmg")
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
