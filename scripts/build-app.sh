#!/bin/bash
# Builds build/SonyHeadphones.app.
#   ./scripts/build-app.sh             build for this Mac
#   ./scripts/build-app.sh install     build for this Mac, put it in Applications and open it
#   ./scripts/build-app.sh universal   build for both Apple silicon and Intel Macs (for releases)
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/SonyHeadphones.app"
ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" Support/Info.plist)

if [ "${1:-}" = "universal" ]; then
    # One build folder per chip, so neither can pick up the other's output; then join them.
    BIN="build/SonyHeadphones-universal"
    mkdir -p build
    for arch in arm64 x86_64; do
        swift build -c release --triple "$arch-apple-macosx13.0" --scratch-path ".build/release-$arch"
    done
    lipo -create \
        "$(swift build -c release --triple arm64-apple-macosx13.0 --scratch-path .build/release-arm64 --show-bin-path)/SonyHeadphones" \
        "$(swift build -c release --triple x86_64-apple-macosx13.0 --scratch-path .build/release-x86_64 --show-bin-path)/SonyHeadphones" \
        -output "$BIN"
else
    swift build -c release
    BIN="$(swift build -c release --show-bin-path)/SonyHeadphones"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SonyHeadphones"
cp Support/Info.plist "$APP/Contents/"
cp Resources/* "$APP/Contents/Resources/"
# Ad-hoc signing alone ties macOS's permissions (Bluetooth) to this exact build, so each
# rebuild asks again and can't reach the headphones until answered. Require only the bundle
# id instead, so the permission carries over to the next build.
codesign --force --sign - -r="designated => identifier \"$ID\"" "$APP"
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
