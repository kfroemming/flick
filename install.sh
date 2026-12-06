#!/bin/bash
set -euo pipefail

# Flick Installer
# Usage:
#   Local repo:   ./install.sh
#   From GitHub:  curl -fsSL https://raw.githubusercontent.com/kfroemming/flick/main/install.sh | bash

REPO="${FLICK_GITHUB_REPO:-kfroemming/flick}"
INSTALL_DIR="/Applications"
APP_NAME="Flick.app"
DEST_APP="$INSTALL_DIR/$APP_NAME"

# If running inside a cloned Flick repository, build and install directly
if [ -f "./Package.swift" ] && [ -f "./build_app.sh" ]; then
    echo "Building Flick from local source..."
    ./build_app.sh
    echo "Installing to $DEST_APP..."
    rm -rf "$DEST_APP"
    cp -R "./build/$APP_NAME" "$DEST_APP"
else
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_DIR"' EXIT

    DOWNLOAD_URL="https://github.com/$REPO/releases/latest/download/Flick.zip"
    echo "Downloading latest Flick release from $DOWNLOAD_URL..."
    curl -fL "$DOWNLOAD_URL" -o "$TMP_DIR/Flick.zip"

    echo "Extracting..."
    ditto -x -k "$TMP_DIR/Flick.zip" "$TMP_DIR"

    echo "Installing to $DEST_APP..."
    rm -rf "$DEST_APP"
    cp -R "$TMP_DIR/$APP_NAME" "$DEST_APP"
fi

# Remove Gatekeeper quarantine attribute for ad-hoc signed GitHub builds
xattr -cr "$DEST_APP" 2>/dev/null || true

# Register with LaunchServices so Spotlight & Raycast index it immediately
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST_APP" || true

echo "Flick installed to $DEST_APP!"
echo "Launching Flick..."
open "$DEST_APP"
