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

- macOS 27.3+ (Apple Silicon)
- Xcode Command Line Tools (`swiftc`)

## Build & Run

```bash
chmod +x build.sh
./build.sh
open build/Disbar.app
```

> **Tip (Persistent Permissions):** `build.sh` automatically signs `Disbar.app` with your local `Apple Development` or `Developer ID Application` certificate if one is present in your keychain (or pass `SIGN_IDENTITY="Your Cert"`). Using a real signing identity keeps your Accessibility & Screen Recording permissions intact across rebuilds. If no certificate is found, it falls back to ad-hoc signing (`-`).

## License

MIT
