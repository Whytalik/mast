#!/bin/bash
# Builds the menu bar app and the blocking daemon into build/.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p build
# no third-party packages or plugins; Homebrew already builds inside its own sandbox
swift build -c release --disable-sandbox
BIN="$(swift build -c release --disable-sandbox --show-bin-path)"
cp "$BIN/MastApp" build/mast
cp "$BIN/MastDaemon" build/blockd
rm -rf build/Mast.app
mkdir -p build/Mast.app/Contents/{MacOS,Resources}
cp Resources/AppIcon.icns build/Mast.app/Contents/Resources/
cp Resources/Info.plist build/Mast.app/Contents/Info.plist
cp build/mast build/Mast.app/Contents/MacOS/mast
codesign --force -s - build/Mast.app
codesign --force -s - build/blockd
echo "Built: $ROOT/build"
