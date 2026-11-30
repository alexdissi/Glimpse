#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

export SDKROOT="${GLIMPSE_SDK:-$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.[0-9]*.sdk 2>/dev/null | sort -V | tail -1)}"
[[ -d "$SDKROOT" ]] || export SDKROOT="$(xcrun --show-sdk-path)"

APP=build/Glimpse.app
CONTENTS=$APP/Contents

echo "→ Compiling"
swift build -c release --product Glimpse
BINARY=$(swift build -c release --show-bin-path)/Glimpse

echo "→ Bundle"
rm -rf build
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BINARY" "$CONTENTS/MacOS/Glimpse"
cp Resources/Info.plist "$CONTENTS/Info.plist"
VERSION=$(tr -d '[:space:]' < VERSION)
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" \
  -c "Set :CFBundleVersion ${GITHUB_RUN_NUMBER:-1}" "$CONTENTS/Info.plist"

echo "→ Icon"
swift Scripts/make-icon.swift build/AppIcon.iconset >/dev/null
iconutil -c icns build/AppIcon.iconset -o "$CONTENTS/Resources/AppIcon.icns"
rm -rf build/AppIcon.iconset

IDENTITY="${GLIMPSE_SIGN_IDENTITY:-$(security find-identity -p codesigning | awk '/"Glimpse Local Signing"/ {print $2; exit}')}"
[[ -n "$IDENTITY" ]] || IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')"
IDENTITY="${IDENTITY:--}"
codesign --force --sign "$IDENTITY" "$APP"
echo "✓ $APP (signed with: $IDENTITY)"

if [[ "${1:-}" == "--install" ]]; then
  osascript -e 'tell application "Glimpse" to quit' 2>/dev/null || true
  sleep 1
  rm -rf /Applications/Glimpse.app
  cp -R "$APP" /Applications/
  open /Applications/Glimpse.app
  echo "✓ Installed: /Applications/Glimpse.app"
fi
