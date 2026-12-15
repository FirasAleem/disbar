cask "disbar" do
  version "1.3.2"
  sha256 "ce5b189f9f85aaf28dae6727c4ae58d9104d6935ee0e602a1585a9ba38831d26"

  url "https://github.com/stuible/disbar/releases/download/v#{version}/Disbar-#{version}.zip"
  name "Disbar"
  desc "Hides the macOS Protection Override Live Activity and menu bar icon"
  homepage "https://github.com/stuible/disbar"

  depends_on macos: :tahoe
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
