#!/usr/bin/env bash
# Builds Clippy.app and Clippy.dmg (universal: Apple silicon + Intel).
#
# Optional environment, for a signed and notarized build:
#   SIGN_IDENTITY       "Developer ID Application: Your Name (TEAMID)"
#   APPLE_ID            Apple ID email used for notarization
#   APPLE_TEAM_ID       10-character team ID
#   APPLE_APP_PASSWORD  app-specific password from appleid.apple.com
# Without SIGN_IDENTITY the app is ad-hoc signed (fine for local use).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
OUT=build
APP="$OUT/Clippy.app"

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> Compiling"
swift build -c release --arch arm64 --arch x86_64
cp .build/apple/Products/Release/Clippy "$APP/Contents/MacOS/Clippy"

echo "==> Info.plist"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" Resources/Info.plist > "$APP/Contents/Info.plist"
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
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp \
    --entitlements Resources/Clippy.entitlements \
    --sign "$SIGN_IDENTITY" "$APP"
else
  echo "    SIGN_IDENTITY not set: ad-hoc signing"
  codesign --force --sign - "$APP"
fi
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> DMG"
STAGE="$OUT/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Clippy" -srcfolder "$STAGE" -ov -format UDZO "$OUT/Clippy.dmg" >/dev/null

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

echo "==> Done: $OUT/Clippy.dmg"
