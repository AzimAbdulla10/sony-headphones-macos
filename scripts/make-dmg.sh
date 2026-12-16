#!/bin/bash
# Builds the app for both Apple silicon and Intel Macs and packs it into
# build/SonyHeadphones-<version>.dmg: open it, drag the app onto Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh universal
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Support/Info.plist)
DMG="build/SonyHeadphones-$VERSION.dmg"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/SonyHeadphones.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Sony Headphones $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
echo "Made $DMG"
