#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

"$SCRIPT_DIR/build_app.sh"

DIST_DIR="$SCRIPT_DIR/dist"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

APP_PATH="$SCRIPT_DIR/build/Flick.app"
ZIP_PATH="$DIST_DIR/Flick.zip"
DMG_PATH="$DIST_DIR/Flick.dmg"
DMG_STAGING="$DIST_DIR/dmg_staging"

echo "Creating Flick.zip..."
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"

echo "Creating Flick.dmg..."
mkdir -p "$DMG_STAGING"
cp -R "$APP_PATH" "$DMG_STAGING/Flick.app"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "Flick" -srcfolder "$DMG_STAGING" -ov -format UDZO "$DMG_PATH"
rm -rf "$DMG_STAGING"

echo ""
echo "Release artifacts created:"
ls -lh "$ZIP_PATH" "$DMG_PATH"
echo ""
echo "SHA-256 Checksums:"
shasum -a 256 "$ZIP_PATH" "$DMG_PATH"
