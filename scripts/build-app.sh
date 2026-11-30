#!/bin/bash
# Builds build/AltTabGesture.app, ad-hoc signs it, and installs to
# /Applications. Set INSTALL=0 to build, sign and verify build/AltTabGesture.app only.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$PWD"
APP="$ROOT/build/AltTabGesture.app"
DEST="/Applications/AltTabGesture.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/AltTabGesture"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/AltTabGesture"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"

if [ "${INSTALL:-1}" = "0" ]; then
    echo "Built $APP (not installed)"
    exit 0
fi

# Quit a running instance so the copy is not in use.
pkill -x AltTabGesture || true
sleep 0.5
rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "Installed $DEST"
