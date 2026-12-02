#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/MacAccent.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"

ARCH_FLAGS=()
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    echo "Building MacAccent (release, universal arm64 + x86_64)..."
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
else
    echo "Building MacAccent (release)..."
fi

# shellcheck disable=SC2086
swift build --package-path "$ROOT_DIR" -c release "${ARCH_FLAGS[@]}" ${SWIFT_BUILD_FLAGS:-}

# shellcheck disable=SC2086
BIN_DIR="$(swift build --package-path "$ROOT_DIR" -c release "${ARCH_FLAGS[@]}" ${SWIFT_BUILD_FLAGS:-} --show-bin-path)"
EXECUTABLE="$BIN_DIR/MacAccent"

if [[ ! -f "$EXECUTABLE" ]]; then
    echo "Error: Built executable not found at $EXECUTABLE" >&2
    exit 1
fi

echo "Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$EXECUTABLE" "$MACOS_DIR/MacAccent"
chmod +x "$MACOS_DIR/MacAccent"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"

echo "Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns"

SIGN_IDENTITY="${SIGN_IDENTITY:--}"
echo "Code signing with identity '$SIGN_IDENTITY'..."
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo ""
echo "Built successfully: $APP_BUNDLE"
echo "Run with:     open \"$APP_BUNDLE\""
echo "Install with: cp -R \"$APP_BUNDLE\" /Applications/"
