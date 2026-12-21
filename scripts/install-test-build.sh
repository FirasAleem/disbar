#!/bin/bash
# Hands a build to the user for testing: quits every running Disbar (test copies
# included), installs the app to /Applications, opens it, and checks that the
# installed copy is the only one running.
#   scripts/install-test-build.sh                 # installs build/Disbar.app
#   scripts/install-test-build.sh path/Disbar.app # installs another copy, e.g. the previous release
set -euo pipefail
cd "$(dirname "$0")/.."
src=${1:-build/Disbar.app}
dest=/Applications/Disbar.app
[[ -d $src ]] || { echo "No app at $src (run ./build.sh first)" >&2; exit 1; }

if pgrep -x Disbar >/dev/null; then
  pkill -x Disbar || true
  for _ in {1..20}; do pgrep -x Disbar >/dev/null || break; sleep 0.25; done
  if pgrep -x Disbar >/dev/null; then pkill -9 -x Disbar || true; sleep 0.5; fi
fi

ditto "$src" "$dest"
open "$dest"
for _ in {1..20}; do pgrep -x Disbar >/dev/null && break; sleep 0.25; done

running=$(pgrep -lf 'Disbar' | grep -v -e pgrep -e install-test-build || true)
others=$(printf '%s\n' "$running" | grep -v "^[0-9]* $dest/Contents/MacOS/Disbar" | grep . || true)
version=$(defaults read "$dest/Contents/Info.plist" CFBundleShortVersionString)
build=$(defaults read "$dest/Contents/Info.plist" CFBundleVersion)

if [[ -z $running ]]; then echo "Disbar didn't start from $dest" >&2; exit 1; fi
if [[ -n $others ]]; then echo "Other Disbar processes are still running:" >&2; echo "$others" >&2; exit 1; fi
if ! cmp -s "$src/Contents/MacOS/Disbar" "$dest/Contents/MacOS/Disbar"; then
  echo "The installed binary doesn't match $src" >&2; exit 1
fi
echo "Running Disbar $version ($build) from $dest, and no other copy."
