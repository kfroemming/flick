# Flick

A native macOS trackpad-gesture window & tile manager. Perform two-finger swipes and pinches on window titlebars, Dock icons, and the Menu Bar to snap, tile, resize, and organize windows effortlessly.

## Installation

### Option 1: Homebrew Cask
```bash
brew tap kfroemming/flick https://github.com/kfroemming/flick
brew install --cask flick
```

### Option 2: One-Line Terminal Install
Downloads the latest release (or builds from source if run inside a cloned repo), installs to `/Applications/Flick.app`, clears macOS quarantine, and launches Flick:

```bash
curl -fsSL https://raw.githubusercontent.com/kfroemming/flick/main/install.sh | bash
```

### Option 3: Download DMG from GitHub Releases
1. Download **`Flick.dmg`** from the [Latest Release](../../releases/latest).
2. Open `Flick.dmg` and drag **Flick.app** into **Applications**.
3. If macOS Gatekeeper warns that Flick is from an unidentified developer (because it is ad-hoc signed without an Apple Developer ID), run:
   ```bash
   xattr -cr /Applications/Flick.app
   ```
   Or right-click **Flick.app** → **Open**.

### Option 4: Build from Source
```bash
git clone https://github.com/kfroemming/flick.git
cd flick
./install.sh
```

> **First Launch:** Grant **Accessibility** access in **System Settings → Privacy & Security → Accessibility** so Flick can detect window titlebars and move/resize windows.

## Gestures

- **Window Titlebar** (or anywhere on a window while holding `Option ⌥`):
  - **Swipe Left / Right:** Snap to Left / Right half (swipe again at edge or super-swipe to throw across displays)
  - **Swipe Up / Down:** Maximize / Restore or Minimize
  - **Diagonal Swipes:** Snap to 2×2 quarter tiles
  - **Swipe & Hold (or hold `Shift ⇧`):** Interactive `2×2`, `3×2`, or `3×3` Grid Overlay (swipe across cells to span multiple tiles)
  - **Pinch In / Out:** Close window (`Shift ⇧` + Pinch In to Quit) / Toggle native Fullscreen
  - **Drag Shared Border:** Drag the divider between two tiled windows to resize both simultaneously
- **Dock Icons:**
  - **Swipe Down / Up:** Hide / Show & Activate app
  - **Swipe Left / Right:** Cycle through the app's windows
  - **Pinch In:** Quit app
- **Menu Bar:**
  - **Swipe Down / Up:** Mission Control / App Exposé
  - **Swipe Left / Right:** Switch Spaces
  - **Pinch In:** Show Desktop
- **Keyboard Fallback:** `⌃⌥ + ← / → / ↑ / ↓ / Return / Delete`

## Releasing (Maintainers)
Tag a release to trigger GitHub Actions and publish `Flick.dmg` + `Flick.zip`:
```bash
git tag v1.0.0
git push origin v1.0.0
```
