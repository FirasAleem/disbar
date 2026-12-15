<p align="center">
  <img src="Assets/icon.png" alt="Disbar App Icon" width="128" height="128">
</p>

# Disbar

A tiny, native macOS 27.3+ utility to hide the persistent **System & App Protection Override** Live Activity and fallback menu bar icon, without disabling SIP or leaving an icon in your Dock or menu bar.


## Download & Install

**[Download the latest release (`Disbar.app`)](https://github.com/stuible/disbar/releases/latest)** (macOS 27.3+, Apple Silicon).

1. **Unzip & install:** Unzip the download and drag `Disbar.app` into your **`/Applications`** folder.
   - *Important:* macOS 27 requires the app to live in `/Applications` so it can match app bundle IDs reliably.
2. **Open Disbar:** Launch `/Applications/Disbar.app`.
3. **Follow the setup walkthrough.** Disbar explains each permission and opens the right System Settings page:
   - **Full Disk Access (required):** macOS keeps its "Allow in the Menu Bar" list in a protected Control Center preferences file. Disbar needs access to mark the Protection Override icon as not allowed.
   - **System & App Protection Override (recommended):** lets Disbar check whether the icon is still showing (for example after a reboot) and remove it automatically. Disbar never moves your mouse.
4. **Turn on the switches:**
   - **Hide Live Activity (All Detected Apps):** hides the Protection Override Live Activity for every app that uses it, including apps you install later.
   - **Hide Fallback Menu Bar Icon:** removes the leftover Protection Override menu bar icon.
   - *(Optional)* **Start Invisibly at Login** so Disbar re-applies everything after a reboot.
5. **Close the window:** Disbar keeps running completely invisibly with no Dock icon and no menu bar icon. Re-open `/Applications/Disbar.app` anytime to change settings.

---

## Why?

In macOS 27.3, apps granted **System & App Protection Override** (formerly *Accessibility* in earlier macOS versions) trigger a persistent Live Activity (and Dynamic Island pill on supported MacBook Pros). Even after turning off the per-app Live Activity switch in System Settings, macOS replaces it with a permanent fallback menu bar icon owned by `AXVisualSupportAgent` that cannot be hidden through normal macOS settings.

### How Disbar Works
- **Hide Live Activity:** calls `_AXAPIUsageSetLiveActivityHiddenForClient` in `/usr/lib/libAccessibility.dylib` for every app macOS lists as a Protection Override client. Disbar follows the public unified log (`MenuBarAgent` Live Activity events) to catch new apps within a second or two, with a 15-second check as a backup.
- **Hide Fallback Menu Bar Icon:** sets `NSStatusItem VisibleCC Item-0 = false` for `AXVisualSupportAgent` and adds it to Control Center's `trackedApplications` list (System Settings → Menu Bar → Allow in the Menu Bar) as not allowed. If the icon still shows, Disbar briefly marks it as allowed and then not allowed again while `MenuBarAgent` is running. `MenuBarAgent` treats that change as the user removing the icon, so no ⌘-drag is needed.
- **Everything else keeps working:** Focus, Live Activities from other apps, and Clock → Notification Center all work normally.
- **SIP stays enabled:** Disbar never modifies system files or requires disabling System Integrity Protection.

---

## Building from Source (Developers)

### Requirements
- **macOS 27.3+** (Apple Silicon)
- **Xcode Command Line Tools** (`xcode-select --install`) for `swiftc` and `clang`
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

### Notarizing a Release Build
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

- Control Center `trackedApplications` allowlist technique from u/JBMLHHT and the r/MacOSBeta community.
- Live Activity log-watching approach inspired by [Dimble (`fif7y/dimble`)](https://github.com/fif7y/dimble).

## License

MIT
