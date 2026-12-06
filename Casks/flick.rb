cask "flick" do
  version "1.0.0"
  sha256 "2295bdc2cbb4561294b050259553a771c37d3191248c5f2118ca055d8bc48ee9"

  url "https://github.com/kfroemming/flick/releases/download/v#{version}/Flick.zip"
  name "Flick"
  desc "Trackpad gesture window and tile manager for macOS"
  homepage "https://github.com/kfroemming/flick"

  depends_on macos: :sonoma

  app "Flick.app"

  postflight_steps do
    system_command "/usr/bin/xattr",
                   args: ["-cr", "/Applications/Flick.app"],
                   sudo: false
  end

  zap trash: [
    "~/Library/Preferences/com.local.FlickTileManager.plist",
  ]
end
