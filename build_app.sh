#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

echo "Building Flick (release)..."
swift build -c release --disable-sandbox

rm -rf "$SCRIPT_DIR/build/Glide.app" "$SCRIPT_DIR/build/Swish.app"
APP_DIR="$SCRIPT_DIR/build/Flick.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp ".build/release/Flick" "$APP_DIR/Contents/MacOS/Flick"
cp "Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

# Ad-hoc codesign so macOS Accessibility permissions persist across launches
codesign --force --deep --sign - "$APP_DIR"

echo "Built $APP_DIR successfully."
