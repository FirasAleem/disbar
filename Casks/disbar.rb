cask "disbar" do
  version "1.3.1"
  sha256 "e5288b020065374aea21f3c7cd9b9334af3fa5b90acd2a32e54432928f004a30"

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
