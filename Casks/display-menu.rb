cask "display-menu" do
  version "0.0.1"
  sha256 :no_check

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
