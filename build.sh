#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Disbar"
APP_BUNDLE="$ROOT_DIR/build/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$ROOT_DIR/Info.plist" "$CONTENTS/Info.plist"
if [[ -d "$ROOT_DIR/Assets/AppIcon.icon" ]] && xcrun --find actool >/dev/null 2>&1; then
    xcrun actool "$ROOT_DIR/Assets/AppIcon.icon" \
        --compile "$RESOURCES_DIR" \
        --output-format human-readable-text \
        --output-partial-info-plist "$(mktemp -t disbar_actool)" \
        --app-icon AppIcon \
        --include-all-app-icons \
        --enable-on-demand-resources NO \
        --development-region en \
        --target-device mac \
        --minimum-deployment-target 27.3 \
        --platform macosx >/dev/null
elif [[ -f "$ROOT_DIR/Assets/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Assets/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

swiftc \
    -O \
    -target arm64-apple-macosx27.3 \
    -parse-as-library \
    -framework AppKit \
    -framework ApplicationServices \
    -framework CoreGraphics \
    -framework QuartzCore \
    -framework ScreenCaptureKit \
    -framework SwiftUI \
    -framework Foundation \
    "$ROOT_DIR/Sources/ProtectionOverrideManager.swift" \
    "$ROOT_DIR/Sources/MenuBarCoverController.swift" \
    "$ROOT_DIR/Sources/DisbarApp.swift" \
    -o "$MACOS_DIR/$APP_NAME"

# Prefer a real Apple Development / Developer ID certificate so macOS TCC permissions
# (Accessibility & Screen Recording) persist across rebuilds. Fall back to ad-hoc ("-").
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Apple Development:|Developer ID Application:/ { print $2; exit }')"
fi
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

echo "Signing with: $SIGN_IDENTITY"
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "Built: $APP_BUNDLE"
