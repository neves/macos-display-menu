cask "display-menu" do
  version "0.0.2"
  sha256 "4e69e628d29c6a103838b44f083d2f5f941892e3bbe9f6bbe487154a32768049"

  url "https://github.com/neves/macos-display-menu/releases/download/v#{version}/DisplayMenu-#{version}-macos-arm64.zip"
  name "DisplayMenu"
  desc "Native macOS menu bar app for switching built-in display scaling sizes"
  homepage "https://github.com/neves/macos-display-menu"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "DisplayMenu.app"

  zap trash: [
    "~/Library/Preferences/com.local.DisplayMenu.plist",
  ]
end
