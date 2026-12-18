<p align="center">
  <img src="Assets/icon.png" alt="Disbar App Icon" width="128" height="128">
</p>

# Disbar

A tiny, native macOS 27.3+ utility to hide the persistent **System & App Protection Override** Live Activity and fallback menu bar icon, without disabling SIP or leaving an icon in your Dock or menu bar.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Assets/screenshots/main-dark.png">
    <img src="Assets/screenshots/main-light.png" alt="Disbar's window: Disbar is on, hiding the Live Activity and its menu bar icon. The Live Activity is set to Hidden for All Apps and the menu bar icon is off." width="500">
  </picture>
</p>

## Features

- **Hides the Protection Override Live Activity** (and the Dynamic Island pill on supported MacBook Pros) for every app that uses it, or only for the apps you choose.
- **Hides the fallback menu bar icon** that macOS shows in its place, and keeps it gone after restarts and wake from sleep.
- **Per-app control:** a list of every app that uses Protection Override, most recently used first, with a switch for each and a choice for apps Disbar hasn't seen yet.
- **Catches new apps within a second or two** by following MenuBarAgent's Live Activity events in the unified log.
- **Stays out of the way:** no Dock or menu bar icon of its own. It runs in the background and opens its window only when you open it.
- **Clear status:** one line at the top of the window says what Disbar is hiding, or what needs attention, with a button to fix it.
- **Keeps SIP on:** Disbar only changes macOS settings files and never touches system files.
- **Undoes itself:** uninstalling restores the menu bar and Live Activity settings Disbar saved before changing them.
- **Updates itself** with Sparkle.

## Download & Install

**[Download the latest release (`Disbar.dmg`)](https://github.com/stuible/disbar/releases/latest)** (macOS 27.3+, Apple Silicon).

Prefer Homebrew? See [Install with Homebrew](#install-with-homebrew).

1. **Install:** Open the DMG and drag **Disbar** onto **Applications**. If you open Disbar from anywhere else, it offers to move itself there.
2. **Open Disbar** and follow the setup assistant:
   - **Full Disk Access (required):** Disbar edits two of macOS's own settings files, in two protected folders:
     - `~/Library/Group Containers/group.com.apple.controlcenter`: Control Center's "Allow in the Menu Bar" list, where Disbar marks the Protection Override icon as not allowed.
     - `~/Library/Preferences`: the `com.apple.universalaccess` list of apps whose Live Activity is hidden.

     macOS 27.3 can grant access to chosen folders instead, but that doesn't work for these two: Control Center's folder also needs macOS's "data from other apps" permission, and macOS won't add `~/Library/Preferences` to the list. Disbar notices as soon as you turn Full Disk Access on, so there's no need to quit and reopen it.
   - **System & App Protection Override (optional):** lets Disbar check whether the icon is still showing (for example after a reboot) and remove it automatically.
   - **Choose what to hide:** the Live Activity for every app, or only for the apps you choose, plus the menu bar icon, and whether Disbar opens at login.
3. **Check the status line** at the top of the window. It says what Disbar is hiding, or what needs attention, with one button to fix it.
   - **Live Activity:** **Hidden for All Apps**, **Hidden for Selected Apps**, or **Shown**.
   - **Hidden for Selected Apps** adds a list of every app that uses Protection Override, most recently used first, each with its own switch. **New apps** decides whether apps Disbar hasn't seen yet are hidden too. **+** adds an app yourself, and **−** removes the selected one from the list and shows its Live Activity again.
   - **Menu bar icon:** on means the icon is shown, as in System Settings › Menu Bar. macOS shows it whenever a Live Activity is hidden, so leave it off to hide both.
4. **Updates** are checked automatically (v1.3.0 and later). Choose **Disbar › Check for Updates…** to check now.
5. **Close the window:** Disbar keeps running invisibly, with no Dock or menu bar icon, as long as it has something to hide. Reopen it from Applications anytime to change settings. **Disbar › Permissions…** reopens the access step.

### Uninstalling
Open Disbar and choose **Disbar › Uninstall Disbar…**. Disbar restores the menu bar and Live Activity settings it saved before changing them, removes itself from Login Items, and moves itself to the Trash.

---

## Why?

In macOS 27.3, apps granted **System & App Protection Override** (formerly *Accessibility* in earlier macOS versions) trigger a persistent Live Activity (and Dynamic Island pill on supported MacBook Pros). Even after turning off the per-app Live Activity switch in System Settings, macOS replaces it with a permanent fallback menu bar icon owned by `AXVisualSupportAgent` that cannot be hidden through normal macOS settings.

Older versions did not save original settings. Disbar leaves settings without a saved original alone.

### How Disbar Works
- **Hide Live Activity:** calls `_AXAPIUsageSetLiveActivityHiddenForClient` in `/usr/lib/libAccessibility.dylib` for each app macOS lists as a Protection Override client: every app, or only the ones you choose. **Shown** leaves Live Activities alone. While either the Live Activity or the menu bar icon is hidden, Disbar follows the public unified log (`MenuBarAgent` Live Activity events) to catch new apps within a second or two, with a 15-second check as a backup.
- **Hide Fallback Menu Bar Icon:** sets `NSStatusItem VisibleCC Item-0 = false` for `AXVisualSupportAgent` and adds it to Control Center's `trackedApplications` list (System Settings → Menu Bar → Allow in the Menu Bar) as not allowed. If the icon still shows, Disbar briefly marks it as allowed and then not allowed again while `MenuBarAgent` is running. `MenuBarAgent` treats that change as the user removing the icon, so no ⌘-drag is needed. When you hide a Live Activity yourself, or after the Mac wakes, Disbar removes the icon as soon as it appears.
- **Everything else keeps working:** Focus, Live Activities from other apps, and Clock → Notification Center all work normally.
- **SIP stays enabled:** Disbar never modifies system files or requires disabling System Integrity Protection.

---

## Install with Homebrew

```bash
brew trust stuible/tap   # newer Homebrew asks you to trust third-party taps once
brew install --cask stuible/tap/disbar
```

Then open Disbar from Applications and follow the setup above. Disbar updates itself, so `brew upgrade` isn't needed. Use `brew uninstall --cask disbar` to remove it. Casks newer than 1.3.3 run Disbar’s restore command before removal. For older casks, use **Uninstall…** in Disbar first.

---

## Building from Source (Developers)

### Requirements
- **macOS 27.3+** (Apple Silicon)
- **Xcode Command Line Tools** (`xcode-select --install`) for `swiftc` and `clang`
  - `build.sh` downloads [Sparkle](https://sparkle-project.org) (used for auto-updates) into `Vendor/` the first time it runs.
  - *Note:* If full Xcode is installed, `build.sh` compiles the native macOS 27 Icon Composer bundle (`Assets/AppIcon.icon`) via `actool` into `Assets.car` + `AppIcon.icns`. On CLT-only machines, it falls back to the prebuilt `Assets/AppIcon.icns`.

### Build & Run Locally
```bash
git clone https://github.com/stuible/disbar.git
cd disbar
chmod +x build.sh
./build.sh
```

Copy the built app to `/Applications` and launch it:
```bash
rm -rf /Applications/Disbar.app
ditto build/Disbar.app /Applications/Disbar.app
open /Applications/Disbar.app
```

### Code Signing & Persistent Permissions
`build.sh` automatically looks for a signing identity in your keychain in this order (or you can override with `SIGN_IDENTITY="Your Cert" ./build.sh`):
1. `Developer ID Application:` signs with `--options runtime --timestamp` (ready for notarization).
2. `Apple Development:` keeps **System & App Protection Override** permission intact across local rebuilds.
3. Ad-hoc (`-`): fallback if no certificate is installed (macOS will require re-granting permission after each rebuild).

### Publishing a Release
`scripts/release.sh` builds the app, notarizes it, creates the DMG and zip, publishes the GitHub release, updates the Sparkle `appcast.xml`, and bumps the cask in [`stuible/homebrew-tap`](https://github.com/stuible/homebrew-tap). It uses the version in `Info.plist` and optional notes from `scripts/notes/<version>.md`. It needs a `notarytool` keychain profile (default `disbar-notary`) and Sparkle's EdDSA key in the keychain (`generate_keys --account disbar`).

### Notarizing a Release Build Manually
If you have a `Developer ID Application` certificate and a `notarytool` keychain profile configured:
```bash
./build.sh
ditto -c -k --sequesterRsrc --keepParent build/Disbar.app /tmp/Disbar-notary.zip
xcrun notarytool submit /tmp/Disbar-notary.zip --keychain-profile "YOUR_PROFILE" --wait
xcrun stapler staple build/Disbar.app
spctl --assess --type execute --verbose=4 build/Disbar.app
```

---

## Credits

- **Hiding the menu bar icon:** the `NSStatusItem VisibleCC Item-0` setting was found by [u/JBMLHHT](https://www.reddit.com/user/JBMLHHT/) in [this r/MacOSBeta thread](https://www.reddit.com/r/MacOSBeta/comments/1yalagn/), with an updated command [shared by @itspdfu](https://x.com/itspdfu/status/2127992406125498643). The Control Center `trackedApplications` allowlist script comes from the [r/MacOSBeta](https://www.reddit.com/r/MacOSBeta/) macOS 27.3 RC thread.
- **Spotting new Live Activities:** the unified-log approach is inspired by [Dimble (`fif7y/dimble`)](https://github.com/fif7y/dimble).
- **Auto-updates:** [Sparkle](https://sparkle-project.org).

## License

MIT
