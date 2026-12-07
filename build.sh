#!/bin/bash
# Builds Afterthought.app next to this script.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=Afterthought.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Afterthought "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp Assets/Afterthought.icns Assets/menubar.png Assets/menubar@2x.png "$APP/Contents/Resources/"
# A real signing identity keeps the Accessibility grant across rebuilds; ad-hoc signing loses it every time.
IDENTITY=$(security find-identity -p codesigning 2>/dev/null | awk -F'"' '/Afterthought Dev|Apple Development/ {print $2; exit}' || true)
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Signed with: ${IDENTITY:-ad-hoc (macOS will forget the Accessibility permission after every build)}"
# Install into /Applications so it shows in Launchpad and can be opened like any app.
pkill -x Afterthought || true
rm -rf "/Applications/$APP"
ditto "$APP" "/Applications/$APP"
echo "Installed /Applications/$APP. Start it with: open /Applications/$APP"
