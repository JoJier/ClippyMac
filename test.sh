#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/System/Library/Frameworks/FoundationModels.framework ]]; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
root="$PWD"
mkdir -p build/tests
cd build/tests
d="$PWD/QA.app/Contents"
mkdir -p "$d/MacOS" "$d/Resources"
cp -R "$root/Resources/." "$d/Resources/"
xcrun swiftc -swift-version 5 -module-cache-path "${CLIPPY_CACHE:-$PWD/cache}" -target arm64-apple-macos14.0 "$root"/Sources/{Balloon,Desktop,Conversation,Film,MessageEditor,LocalModel,History}.swift "$root/Tests/main.swift" -o "$d/MacOS/QA"
"$d/MacOS/QA"
# The input method test runs as a plain binary, without a window server.
xcrun swiftc -swift-version 5 -module-cache-path "${CLIPPY_CACHE:-$PWD/cache}" -target arm64-apple-macos14.0 "$root"/Sources/{Balloon,Desktop,Conversation,Film,MessageEditor,LocalModel,History}.swift "$root/Tests/Composition/main.swift" -o "$PWD/CompositionCheck"
"$PWD/CompositionCheck"
