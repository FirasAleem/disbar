<h1 align="center">
  <img src="Assets/readme-header.svg" alt="Disbar" width="188" height="64">
</h1>

<p align="center">
  Hide the <strong>System &amp; App Protection Override</strong> Live Activity and menu bar icon.
</p>

<p align="center">
  <strong><a href="https://github.com/stuible/disbar/releases/latest">Download Disbar</a></strong>
  &nbsp;·&nbsp; <a href="#install-with-homebrew">Install with Homebrew</a>
  &nbsp;·&nbsp; macOS 27.3 and 27.4
</p>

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

## Download & Install

**[Download the latest release (`Disbar.dmg`)](https://github.com/stuible/disbar/releases/latest)** (macOS 27.3+, Apple Silicon).

1. **Install:** Open the DMG and drag **Disbar** onto **Applications**. If you open Disbar from anywhere else, it offers to move itself there.
2. **Open Disbar** and follow the setup assistant:
   - **Allow access (required):** Disbar changes two of macOS's own settings files, and asks for access to just those two. It doesn't need Full Disk Access.
     - **Menu bar settings:** Control Center's `Preferences` folder (`~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences`), which lists the menu bar icons. Disbar marks the Protection Override icon as hidden there.
     - **Live Activity settings:** `~/Library/Preferences/com.apple.universalaccess.plist`, macOS's list of apps with a hidden Live Activity. Disbar adds apps to it.

     To allow them:
     1. Click **Allow…** next to **Menu bar settings**. If macOS asks whether Disbar can access data from other apps, click **Allow**.
     2. In the window that opens, click **Allow**. It's already open on the right folder.
     3. Click **Allow…** next to **Live Activity settings**, select `com.apple.universalaccess.plist` (the only file you can select), then click **Allow**.

     Disbar changes nothing else, and nothing leaves your Mac. If you can't select a file, open **Can't select a file? Use Full Disk Access instead** in Disbar for the steps.

   - **System & App Protection Override (optional):** lets Disbar check whether the icon is still showing (for example after a reboot) and remove it automatically.
     1. Click **Open Settings…**
     2. Click **+** below the list, choose **Disbar**, then click **Add**.
     3. Click **OK** next to each item, then **Allow System & App Protection Override**.
     4. Enter your password if asked.
   - **Choose what to hide:** the Live Activity for every app, or only for the apps you choose, plus the menu bar icon, and whether Disbar opens at login.
3. **Check the status line** at the top of the window. It says what Disbar is hiding, or what needs attention, with one button to fix it.
   - **Live Activity:** **Hidden for All Apps**, **Hidden for Selected Apps**, or **Shown**.
   - **Hidden for Selected Apps** adds a list of every app that uses Protection Override, most recently used first, each with its own switch. **New apps** decides whether apps Disbar hasn't seen yet are hidden too. **+** adds an app yourself, and **−** removes the selected one from the list and shows its Live Activity again.
   - **Menu bar icon:** on means the icon is shown, as in System Settings › Menu Bar. macOS shows it whenever a Live Activity is hidden, so leave it off to hide both.
4. **Updates** are checked automatically (v1.3.0 and later). Choose **Disbar › Check for Updates…** to check now.
5. **Close the window:** Disbar keeps running invisibly, with no Dock or menu bar icon, as long as it has something to hide. Reopen it from Applications anytime to change settings. **Disbar › Permissions…** reopens the access step.

### Uninstalling

Open Disbar and choose **Disbar › Uninstall Disbar…**. Disbar restores the menu bar and Live Activity settings it saved before changing them, removes itself from Login Items, and moves itself to the Trash. Afterwards you can remove its access in **System Settings › Privacy & Security**.

## Why?

On macOS 27.3 and later, apps granted **System & App Protection Override** (formerly _Accessibility_ in earlier macOS versions) trigger a persistent Live Activity (and Dynamic Island pill on supported MacBook Pros). Even after turning off the per-app Live Activity switch in System Settings, macOS replaces it with a permanent fallback menu bar icon owned by `AXVisualSupportAgent` that cannot be hidden through normal macOS settings.

Older versions did not save original settings. Disbar leaves settings without a saved original alone.

### How Disbar Works

- **Hide Live Activity:** calls `_AXAPIUsageSetLiveActivityHiddenForClient` in `/usr/lib/libAccessibility.dylib` for each app macOS lists as a Protection Override client: every app, or only the ones you choose. **Shown** leaves Live Activities alone. While either the Live Activity or the menu bar icon is hidden, Disbar follows the public unified log (`MenuBarAgent` Live Activity events) to catch new apps within a second or two, with a 15-second check as a backup.
- **Hide Fallback Menu Bar Icon:** uses `CFPreferences` to turn off `AXVisualSupportAgent`’s status item in both user-wide and Mac-specific preferences. In Control Center’s `trackedApplications` list, Disbar changes only `isAllowed` for an existing entry, preserving its other settings. If the icon still shows, Disbar briefly marks it as allowed and then not allowed again while `MenuBarAgent` is running. `MenuBarAgent` treats that change as the user removing the icon, so no ⌘-drag is needed. When you hide a Live Activity yourself, or after the Mac wakes, Disbar removes the icon as soon as it appears.
- **Access to just two settings files:** both are protected by macOS. Choosing each one in an Open panel inside Disbar gives Disbar access to only that file or folder, and Control Center's folder also gets macOS's "data from other apps" permission. macOS remembers both, and Disbar also keeps a security-scoped bookmark for each. The folder chooser under System Settings › Full Disk Access is a different route that refuses these locations, so earlier versions required Full Disk Access ([#11](https://github.com/stuible/disbar/issues/11)). AXVisualSupportAgent's Mac-specific preferences need no permission.
- **Everything else keeps working:** Focus, Live Activities from other apps, and Clock → Notification Center all work normally.
- **SIP stays enabled:** Disbar never modifies system files or requires disabling System Integrity Protection.

## Install with Homebrew

```bash
brew trust stuible/tap   # newer Homebrew asks you to trust third-party taps once
brew install --cask stuible/tap/disbar
```

Then open Disbar from Applications and follow the setup above. Disbar updates itself, so `brew upgrade` isn't needed. Use `brew uninstall --cask disbar` to remove it. Casks newer than 1.3.3 run Disbar’s restore command before removal. For older casks, use **Uninstall…** in Disbar first.

## Building from Source (Developers)

### Requirements

- **macOS 27.3+** (Apple Silicon)
- **Xcode Command Line Tools** (`xcode-select --install`) for `swiftc` and `clang`
  - `build.sh` downloads [Sparkle](https://sparkle-project.org) (used for auto-updates) into `Vendor/` the first time it runs.
  - _Note:_ If full Xcode is installed, `build.sh` compiles the native macOS 27 Icon Composer bundle (`Assets/AppIcon.icon`) via `actool` into `Assets.car` + `AppIcon.icns`. On CLT-only machines, it falls back to the prebuilt `Assets/AppIcon.icns`.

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

macOS ties Disbar's file access and Protection Override permission to its signing identity and bundle ID. To test setup from scratch without touching an installed copy's permissions, copy the build to a path containing `/build/` (Disbar offers to move itself to Applications from anywhere else), give it a different `CFBundleIdentifier`, and re-sign it ad hoc. Ad-hoc copies hide and show the menu bar icon more slowly than a signed build in /Applications, so check speed with a signed build.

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

## Credits

- **Hiding the menu bar icon:** the `NSStatusItem VisibleCC Item-0` setting was found by [u/JBMLHHT](https://www.reddit.com/user/JBMLHHT/) in [this r/MacOSBeta thread](https://www.reddit.com/r/MacOSBeta/comments/1yalagn/), with an updated command [shared by @itspdfu](https://x.com/itspdfu/status/2127992406125498643). The Control Center `trackedApplications` allowlist script comes from the [r/MacOSBeta](https://www.reddit.com/r/MacOSBeta/) macOS 27.3 RC thread.
- **Access without Full Disk Access:** [NoLive (`syscl/NoLive`)](https://github.com/syscl/NoLive) by [@syscl](https://github.com/syscl) showed that per-file grants work. [@Ein-Tim](https://github.com/Ein-Tim) pointed us to it, and [@adinklotz](https://github.com/adinklotz) asked for narrower permissions in [#11](https://github.com/stuible/disbar/issues/11).
- **Spotting new Live Activities:** the unified-log approach is inspired by [Dimble (`fif7y/dimble`)](https://github.com/fif7y/dimble).
- **Auto-updates:** [Sparkle](https://sparkle-project.org).

## License

MIT
