#!/bin/bash
# Builds build/SonyHeadphones.app. With "install", also puts it in Applications and opens it.
#   ./scripts/build-app.sh            build only
#   ./scripts/build-app.sh install    build, install, open
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/SonyHeadphones"
APP="build/SonyHeadphones.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Support/Info.plist "$APP/Contents/"
cp Resources/* "$APP/Contents/Resources/"
# Ad-hoc signing alone ties macOS's permissions (Bluetooth) to this exact build, so each
# rebuild asks again and can't reach the headphones until answered. Require only the bundle
# id instead, so the permission carries over to the next build.
codesign --force --sign - -r='designated => identifier "local.sony-headphones"' "$APP"
echo "Built $APP"

if [ "${1:-}" = "install" ]; then
    DEST=/Applications
    [ -w "$DEST" ] || DEST="$HOME/Applications"
    mkdir -p "$DEST"
    # Replace a running copy (also one started with `swift run`)
    if pkill -x SonyHeadphones; then sleep 1; fi
    rm -rf "$DEST/SonyHeadphones.app"
    cp -R "$APP" "$DEST/"
    open "$DEST/SonyHeadphones.app"
    echo "Installed $DEST/SonyHeadphones.app"
fi
