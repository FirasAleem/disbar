cask "disbar" do
  version "1.3.0"
  sha256 "3bacc888c9d85954ea375050c480b1d4e6d009836fb8dcef2540a0bbb78314fa"

  url "https://github.com/stuible/disbar/releases/download/v#{version}/Disbar-#{version}.zip"
  name "Disbar"
  desc "Hides the macOS Protection Override Live Activity and menu bar icon"
  homepage "https://github.com/stuible/disbar"

  depends_on macos: ">= :tahoe"
  depends_on arch: :arm64

  auto_updates true

  app "Disbar.app"

  uninstall quit: "com.stuible.Disbar"

  zap trash: [
    "~/Library/Preferences/com.stuible.Disbar.plist",
    "~/Library/Caches/com.stuible.Disbar",
    "~/Library/HTTPStorages/com.stuible.Disbar",
  ]
end
