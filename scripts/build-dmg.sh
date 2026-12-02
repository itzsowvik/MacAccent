#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/MacAccent.app"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT_DIR/Resources/Info.plist")"
DMG_NAME="MacAccent-${VERSION}.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
SHA_PATH="${DMG_PATH}.sha256"
STAGE_DIR="$BUILD_DIR/dmg-stage"

if [[ "${SKIP_APP_BUILD:-0}" != "1" ]]; then
    UNIVERSAL="${UNIVERSAL:-1}" "$ROOT_DIR/scripts/build-app.sh"
fi

if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "Error: App bundle not found at $APP_BUNDLE" >&2
    exit 1
fi

echo "Staging DMG contents in $STAGE_DIR..."
rm -rf "$STAGE_DIR" "$DMG_PATH" "$SHA_PATH"
mkdir -p "$STAGE_DIR"

ditto "$APP_BUNDLE" "$STAGE_DIR/MacAccent.app"
ln -s /Applications "$STAGE_DIR/Applications"

if [[ -f "$APP_BUNDLE/Contents/Resources/AppIcon.icns" ]]; then
    cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$STAGE_DIR/.VolumeIcon.icns"
fi

echo "Creating compressed DMG at $DMG_PATH..."
hdiutil create \
    -volname "MacAccent" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH"

rm -rf "$STAGE_DIR"

if [[ -n "${SIGN_IDENTITY:-}" && "${SIGN_IDENTITY}" != "-" ]]; then
    echo "Signing DMG with identity '$SIGN_IDENTITY'..."
    codesign --force --sign "$SIGN_IDENTITY" "$DMG_PATH"
fi

echo "Verifying DMG integrity..."
hdiutil verify "$DMG_PATH"

(
    cd "$BUILD_DIR"
    shasum -a 256 "$DMG_NAME" > "$SHA_PATH"
)

echo ""
echo "DMG ready:  $DMG_PATH"
echo "SHA-256:    $(cat "$SHA_PATH")"
echo "Arch info:  $(lipo -info "$APP_BUNDLE/Contents/MacOS/MacAccent")"
