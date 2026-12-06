cask "flick" do
  version "1.0.0"
  sha256 "2295bdc2cbb4561294b050259553a771c37d3191248c5f2118ca055d8bc48ee9"

  url "https://github.com/kfroemming/flick/releases/download/v#{version}/Flick.zip"
  name "Flick"
  desc "Trackpad gesture window and tile manager for macOS"
  homepage "https://github.com/kfroemming/flick"

  depends_on macos: :sonoma

  app "Flick.app"

  caveats <<~EOS
    Flick is ad-hoc signed. If macOS Gatekeeper blocks it on first launch, run:
      xattr -cr /Applications/Flick.app
    (Or install with: brew install --cask --no-quarantine kfroemming/tap/flick)
  EOS

  zap trash: [
    "~/Library/Preferences/com.local.FlickTileManager.plist",
  ]
end
