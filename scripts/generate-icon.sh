#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

ICONSET="$TMP_DIR/AppIcon.iconset"
mkdir -p "$ICONSET"

swift "$ROOT_DIR/scripts/generate-icon.swift" "$TMP_DIR/icon_1024x1024.png"
cp "$TMP_DIR/icon_1024x1024.png" "$ROOT_DIR/Resources/AppIcon.png"

sips -z 16 16 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$TMP_DIR/icon_1024x1024.png" --out "$ICONSET/icon_512x512.png" >/dev/null
cp "$TMP_DIR/icon_1024x1024.png" "$ICONSET/icon_512x512@2x.png"

mkdir -p "$ROOT_DIR/Resources"
iconutil -c icns "$ICONSET" -o "$ROOT_DIR/Resources/AppIcon.icns"
echo "Wrote $ROOT_DIR/Resources/AppIcon.icns"
