#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"
APP_NAME="Slate"
BUILD_DIR="$ROOT_DIR/build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"

echo "Building $APP_NAME ($CONFIG)…"
swift build --package-path "$ROOT_DIR" -c "$CONFIG" --product "$APP_NAME"

BIN_DIR="$(swift build --package-path "$ROOT_DIR" -c "$CONFIG" --show-bin-path)"
BINARY="$BIN_DIR/$APP_NAME"
RESOURCE_BUNDLE="$BIN_DIR/Slate_SlateUI.bundle"

if [[ ! -x "$BINARY" ]]; then
    echo "error: expected binary at $BINARY" >&2
    exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BINARY" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
if [[ ! -d "$RESOURCE_BUNDLE" ]]; then
    echo "error: expected resource bundle at $RESOURCE_BUNDLE" >&2
    exit 1
fi
cp -R "$RESOURCE_BUNDLE" "$APP_DIR/Contents/Resources/"
printf 'APPL????' > "$APP_DIR/Contents/PkgInfo"

# Ad-hoc signing is enough for a locally built app and keeps future
# notification and global-shortcut permissions attached to a stable bundle ID.
codesign --force --deep --sign - --timestamp=none "$APP_DIR" >/dev/null

echo "Built $APP_DIR"
