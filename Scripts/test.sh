#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

export SDKROOT="${GLIMPSE_SDK:-$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.[0-9]*.sdk 2>/dev/null | sort -V | tail -1)}"
[[ -d "$SDKROOT" ]] || export SDKROOT="$(xcrun --show-sdk-path)"

TOOLS=/Library/Developer/CommandLineTools/Library/Developer
if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools ]]; then
  swift test \
    -Xswiftc -F$TOOLS/Frameworks \
    -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing \
    -Xlinker -F$TOOLS/Frameworks \
    -Xlinker -rpath -Xlinker $TOOLS/Frameworks \
    -Xlinker -rpath -Xlinker $TOOLS/usr/lib \
    "$@"
else
  swift test "$@"
fi
