cask "flick" do
  version "1.0.0"
  sha256 "4ca89259c707b188f00e0b21f125ca30cbc4507a52f42e89139ee7944b831423"

  url "https://github.com/kfroemming/flick/releases/download/v#{version}/Flick.zip"
  name "Flick"
  desc "Trackpad gesture window and tile manager for macOS"
  homepage "https://github.com/kfroemming/flick"

  depends_on macos: :sonoma

  app "Flick.app"

  caveats <<~EOS
    Flick is ad-hoc signed. If macOS Gatekeeper blocks it on first launch, run:
      xattr -cr /Applications/Flick.app
  EOS

  zap trash: [
    "~/Library/Preferences/com.local.FlickTileManager.plist",
  ]
end
