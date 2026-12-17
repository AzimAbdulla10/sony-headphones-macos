#!/bin/bash
# Builds the app for both Apple silicon and Intel Macs and packs it into
# build/SonyHeadphoneControl-<version>.dmg: open it, drag the app onto Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh universal
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Support/Info.plist)
DMG="build/SonyHeadphoneControl-$VERSION.dmg"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "build/Sony Headphone Control.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Sony Headphone Control $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
echo "Made $DMG"
