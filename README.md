<p align="center">
  <img src="Assets/icon.png" alt="Disbar App Icon" width="128" height="128">
</p>

# Disbar

A tiny, native macOS 27.3+ utility to hide the persistent **System & App Protection Override** Live Activity and fallback menu bar icon — without disabling SIP or leaving an icon in your Dock or menu bar.

## Why?

In macOS 27.3 (Golden Gate), apps with Accessibility / System & App Protection Override privileges trigger a persistent Live Activity (and Dynamic Island pill on supported MacBook Pros). Even after turning off the per-app Live Activity switch in System Settings, macOS replaces it with a permanent fallback menu bar icon owned by `AXVisualSupportAgent` that cannot be hidden by AppKit or menu bar managers.

## What Disbar Does

1. **Hide Live Activity (All Detected Apps):** Uses the private `_AXAPIUsageSetLiveActivityHiddenForClient` API in `/usr/lib/libAccessibility.dylib` to suppress the Live Activity for all detected apps immediately without per-app admin prompts.
2. **Hide Fallback Menu Bar Icon:** Tracks `AXVisualSupportAgent`'s menu bar extra via Accessibility and renders an opaque patch directly above it (window layer 26, below dropdown menus) using one-shot `ScreenCaptureKit` captures of the pixels *underneath* the menu bar (excluding `MenuBarAgent` and `AXVisualSupportAgent`).
3. **Zero visual footprint:** Runs as an `LSUIElement` app — closing the settings window leaves no Dock icon and no menu bar icon. Re-open `Disbar.app` anytime to adjust settings.

## Requirements

- **macOS 27.3+** (Apple Silicon)
- **Xcode Command Line Tools** (`xcode-select --install`) to build from source with `swiftc`
- **SIP can stay enabled** — Disbar does not modify system files or disable System Integrity Protection

## Permissions Required (and Why)

Disbar does **not** need root/admin privileges, but macOS requires two standard Privacy & Security permissions for the menu bar cover-up to work. You can grant both directly from Disbar's settings window:

1. **Accessibility** (*System Settings → Privacy & Security → Accessibility*)
   - **Why it's needed:** macOS does not expose a public API to get the exact screen coordinates of another process's menu bar icon. Disbar uses the Accessibility API (`AXUIElement`) to locate `AXVisualSupportAgent`'s *"System & App Protection Override in use"* menu bar item so it knows where to place the cover patch across all connected displays — and only when the icon is actually present.
   - **Also used for:** The optional **Move Icon Far Left** helper (if you want Disbar to Command-drag the icon to the far left of your menu bar icons so it never leaves a gap between your other icons).

2. **Screen & System Audio Recording** (*System Settings → Privacy & Security → Screen & System Audio Recording*)
   - **Why it's needed:** To blend seamlessly with dynamic wallpapers, Spaces, translucent windows, and Show Desktop animations, Disbar uses one-shot `ScreenCaptureKit` (`SCScreenshotManager`) captures of the small strip *underneath* the menu bar (explicitly excluding `MenuBarAgent`, `AXVisualSupportAgent`, and Disbar's own overlay). Because it uses one-shot screenshots rather than a continuous capture stream, it does **not** trigger a persistent purple Screen Recording indicator in the menu bar.
   - **Optional:** If you'd rather not grant Screen Recording, you can switch the fill mode in Disbar's window to **Picked Color** and sample your menu bar color with the eyedropper instead.

> **Note:** Disbar does not record, store, or transmit anything off your Mac — all captures stay in memory solely to paint the ~28×24 pt cover patch.

## Setup & Build

1. Clone the repository and build the app bundle:
   ```bash
   git clone https://github.com/stuible/disbar.git
   cd disbar
   chmod +x build.sh
   ./build.sh
   ```
2. Move `build/Disbar.app` to `/Applications` (recommended so Login Items and permissions stay tied to a stable path) and open it:
   ```bash
   cp -R build/Disbar.app /Applications/
   open /Applications/Disbar.app
   ```
3. In the Disbar window:
   - Toggle **Hide Live Activity** on (takes effect immediately, no permissions required).
   - Toggle **Hide Fallback Menu Bar Icon** on and click **Grant Access** for **Accessibility** and **Screen Recording** when prompted.
   - Optionally click **Move Icon Far Left** (or hold `⌘` and drag the icon to the far left of your menu bar icons yourself) so hiding it doesn't leave a gap.
   - Enable **Start Invisibly at Login** if you want Disbar to run automatically after rebooting.
4. Close the window — Disbar keeps running invisibly with no Dock or menu bar icon. Re-open `/Applications/Disbar.app` anytime to change settings.

> **Tip for Developers (Persistent Permissions Across Rebuilds):** `build.sh` automatically signs `Disbar.app` with your local `Apple Development` or `Developer ID Application` certificate if one is present in your keychain (or pass `SIGN_IDENTITY="Your Cert"`). Using a real signing identity keeps your Accessibility & Screen Recording permissions intact across rebuilds. If no certificate is found, it falls back to ad-hoc signing (`-`), in which case macOS will require re-granting permissions after rebuilding.

## License

MIT
