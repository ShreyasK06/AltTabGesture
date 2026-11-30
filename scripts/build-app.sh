#!/bin/bash
# Builds build/AltTabGesture.app, signs it, and installs to /Applications.
# Set INSTALL=0 to build, sign and verify build/AltTabGesture.app only.
#
# Signing: if a code-signing identity named "AltTabGesture Local Signing" exists in your keychain
# (see scripts/make-signing-identity.sh) it is used, so the app keeps the same identity across
# rebuilds and macOS keeps its Accessibility permission. Set SIGN_IDENTITY to use another identity.
# Without one the app is signed ad hoc, which changes its identity on every build.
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

IDENTITY="${SIGN_IDENTITY:-AltTabGesture Local Signing}"
if security find-identity -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
    echo "Signing with identity: $IDENTITY"
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "Signing ad hoc (no \"$IDENTITY\" identity found; Accessibility must be re-granted after each rebuild)"
    codesign --force --sign - "$APP"
fi
codesign --verify --verbose "$APP"

if [ "${INSTALL:-1}" = "0" ]; then
    echo "Built $APP (not installed)"
    exit 0
fi

if [ ! -w /Applications ]; then
    echo "error: /Applications is not writable; cannot install. Use INSTALL=0 to build only." >&2
    exit 1
fi

# Quit a running instance so the copy is not in use. This also stops a `swift run` dev instance.
pkill -x AltTabGesture || true
sleep 0.5
rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "Installed $DEST"

OLD="$HOME/Applications/AltTabGesture.app"
if [ -e "$OLD" ]; then
    echo "WARNING: an older copy exists at $OLD (not removed)." >&2
    echo "  Turn off Launch at Login in it, quit it, delete it, and re-grant Accessibility to $DEST." >&2
fi
