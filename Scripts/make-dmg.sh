#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Glimpse.app
DMG=build/Glimpse.dmg
STAGE=build/dmg

[[ -d "$APP" ]] || { echo "build/Glimpse.app is missing, run ./Scripts/build.sh first"; exit 1; }

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "Glimpse" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG" >/dev/null
rm -rf "$STAGE"

echo "✓ $DMG ($(du -h "$DMG" | cut -f1))"
shasum -a 256 "$DMG"
