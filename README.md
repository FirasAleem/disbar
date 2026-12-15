<p align="center">
  <img src="Assets/icon.png" alt="Disbar App Icon" width="128" height="128">
</p>

# Disbar

A tiny, native macOS 27.3+ utility to hide the persistent **System & App Protection Override** Live Activity and fallback menu bar icon — without disabling SIP or leaving an icon in your Dock or menu bar.

## Download

**[Download the latest release (`Disbar.app`)](https://github.com/stuible/disbar/releases/latest)**

1. Unzip and drag `Disbar.app` into `/Applications` (required so macOS 27 matches bundle IDs reliably).
2. If macOS Gatekeeper blocks the first launch (not notarized with a Developer ID), run:
   ```bash
   xattr -cr /Applications/Disbar.app
   open /Applications/Disbar.app
   ```

## Why?

In macOS 27.3 (Golden Gate), apps with Accessibility / System & App Protection Override privileges trigger a persistent Live Activity (and Dynamic Island pill on supported MacBook Pros). Even after turning off the per-app Live Activity switch in System Settings, macOS replaces it with a permanent fallback menu bar icon owned by `AXVisualSupportAgent` that cannot be hidden by AppKit or menu bar managers.

## What Disbar Does

1. **Hide Live Activity (All Detected Apps):** Uses the private `_AXAPIUsageSetLiveActivityHiddenForClient` API in `/usr/lib/libAccessibility.dylib` to suppress the Live Activity for all detected apps immediately without per-app admin prompts.
2. **Hide Fallback Menu Bar Icon:** Uses macOS 27's private `MenuBarClientCore` (`MBAssessmentModeAssertion`) to natively hide `AXVisualSupportAgent`'s menu bar extra across all connected displays and reflow the menu bar cleanly — no overlay windows, no pixel capture, and no Screen Recording permission required. Automatically keeps every other running app's menu bar icon visible and preserves clicking the clock to open Notification Center.
3. **Zero visual footprint:** Runs as an `LSUIElement` app — closing the settings window leaves no Dock icon and no menu bar icon. Re-open `Disbar.app` anytime to adjust settings.

## Requirements

- **macOS 27.3+** (Apple Silicon)
- **Xcode Command Line Tools** (`xcode-select --install`) to build from source with `swiftc` (full Xcode's `actool` compiles `Assets/AppIcon.icon`; CLT-only builds fall back to `Assets/AppIcon.icns`)
- **SIP can stay enabled** — Disbar does not modify system files or disable System Integrity Protection

## Permissions Required (and Why)

Disbar does **not** need root/admin privileges and does **not** need Screen Recording permission.

1. **Accessibility** (*System Settings → Privacy & Security → Accessibility*) — **Optional, recommended**
   - **Why it's needed:** Holding a `MenuBarClientCore` assessment-mode visibility assertion causes macOS 27 to ignore clicks on the menu bar clock. With Accessibility granted, Disbar detects clicks on the clock (`com.apple.menuextra.clock`), briefly lifts the assertion for ~80 ms to replay the click so **Notification Center opens normally**, and immediately restores hiding.
   - Hiding both the Live Activity and the fallback menu bar icon works even without Accessibility.

## Setup & Build

1. Clone the repository and build the app bundle:
   ```bash
   git clone https://github.com/stuible/disbar.git
   cd disbar
   chmod +x build.sh
   ./build.sh
   ```
2. Move `build/Disbar.app` to `/Applications` (required so macOS 27 matches bundle IDs reliably and Login Items / permissions stay tied to a stable path) and open it:
   ```bash
   cp -R build/Disbar.app /Applications/
   open /Applications/Disbar.app
   ```
3. In the Disbar window:
   - Toggle **Hide Live Activity** on (takes effect immediately, no permissions required).
   - Toggle **Hide Fallback Menu Bar Icon** on.
   - Click **Grant Access...** for **Accessibility** if you want clicking the menu bar clock to keep opening Notification Center.
   - Enable **Start Invisibly at Login** if you want Disbar to run automatically after rebooting.
4. Close the window — Disbar keeps running invisibly with no Dock or menu bar icon. Re-open `/Applications/Disbar.app` anytime to change settings.

> **Tip for Developers (Persistent Permissions Across Rebuilds):** `build.sh` automatically signs `Disbar.app` with your local `Apple Development` or `Developer ID Application` certificate if one is present in your keychain (or pass `SIGN_IDENTITY="Your Cert"`). Using a real signing identity keeps your Accessibility permission intact across rebuilds. If no certificate is found, it falls back to ad-hoc signing (`-`).

## Credits

- Native macOS 27 `MenuBarClientCore` visibility & clock-click passthrough technique inspired by [Hidden Bar (`consolelabs/hidden`)](https://github.com/consolelabs/hidden).

## License

MIT
