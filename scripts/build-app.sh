#!/bin/bash
# Builds build/AltTabGesture.app, ad-hoc signs it, and installs to ~/Applications.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$PWD"
APP="$ROOT/build/AltTabGesture.app"
DEST="$HOME/Applications/AltTabGesture.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/AltTabGesture"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/AltTabGesture"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"

mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "Installed $DEST"
