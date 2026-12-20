#!/bin/bash
# Packages an app into a drag-to-Applications DMG with a laid-out window.
#   scripts/make_dmg.sh <Disbar.app> <out.dmg>
# Laying out the window drives Finder, so macOS may ask once to allow Terminal to control Finder.
# If that's refused, the DMG is still made, just without the layout.
set -euo pipefail

APP="$1"
DMG="$2"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VOLNAME="Disbar"
WORK="$(mktemp -d)"
MOUNT="/Volumes/$VOLNAME"
ATTACHED=0
trap 'if [[ "$ATTACHED" -eq 1 ]]; then hdiutil detach "$MOUNT" -quiet 2>/dev/null || true; fi; rm -rf "$WORK"' EXIT

if [[ -d "$MOUNT" ]]; then echo "error: $MOUNT is already mounted; eject it first" >&2; exit 1; fi

mkdir "$WORK/stage" "$WORK/stage/.background"
ditto "$APP" "$WORK/stage/Disbar.app"
ln -s /Applications "$WORK/stage/Applications"
swift "$ROOT_DIR/scripts/dmg_background.swift" "$WORK/bg1x.png" 1
swift "$ROOT_DIR/scripts/dmg_background.swift" "$WORK/bg2x.png" 2
tiffutil -cathidpicheck "$WORK/bg1x.png" "$WORK/bg2x.png" -out "$WORK/stage/.background/background.tiff" 2>/dev/null

hdiutil create -volname "$VOLNAME" -srcfolder "$WORK/stage" -ov -format UDRW -fs HFS+ "$WORK/rw.dmg" >/dev/null
hdiutil attach "$WORK/rw.dmg" -mountpoint "$MOUNT" -nobrowse -noautoopen -quiet
ATTACHED=1

if ! osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLNAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 740, 440}
        set opts to the icon view options of container window
        set arrangement of opts to not arranged
        set icon size of opts to 112
        set text size of opts to 13
        set background picture of opts to file ".background:background.tiff"
        set position of item "Disbar.app" of container window to {140, 150}
        set position of item "Applications" of container window to {400, 150}
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT
then
    echo "warning: couldn't lay out the DMG window (Finder automation refused?); continuing without it" >&2
fi

sync
hdiutil detach "$MOUNT" -quiet
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG" >/dev/null
echo "DMG: $DMG"
