#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ -f /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/System/Library/Frameworks/FoundationModels.framework/Modules/FoundationModels.swiftmodule/arm64e-apple-macos.swiftinterface ] || [ -d /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/System/Library/Frameworks/FoundationModels.framework ]; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
if [[ ! -f Resources/actions.json || ! -f Resources/frames.png || ! -f Resources/1.wav ]]; then
    echo 'Please run python3 Scripts/prepare_assets.py first.' >&2
    exit 1
fi
if [[ ! -x build/ClippyLLM || Native/infer.cpp -nt build/ClippyLLM || Scripts/build_local.py -nt build/ClippyLLM ]]; then
    python3 Scripts/build_local.py
fi
build="${1:-$PWD/build}"
mkdir -p "$build"
build="$(cd "$build" && pwd)"
app="$build/小夹.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
mkdir -p "$app/Contents/Helpers"
cp build/ClippyLLM "$app/Contents/Helpers/"
cp build/llama-LICENSE.txt "$app/Contents/Resources/"
cp -R Resources/. "$app/Contents/Resources/"
cp Info.plist "$app/Contents/Info.plist"
xcrun swiftc -swift-version 5 -target arm64-apple-macos14.0 -module-cache-path "${CLIPPY_CACHE:-$build/ModuleCache}" -O -whole-module-optimization Sources/*.swift -o "$app/Contents/MacOS/ClippyMate"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "$app"
