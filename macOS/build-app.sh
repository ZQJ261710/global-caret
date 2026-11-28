#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

swift build -c release --arch arm64 --scratch-path .build/arm64
arm_binary="$(swift build -c release --arch arm64 --scratch-path .build/arm64 --show-bin-path)/GlobalCaretMac"
swift build -c release --arch x86_64 --scratch-path .build/x86_64
intel_binary="$(swift build -c release --arch x86_64 --scratch-path .build/x86_64 --show-bin-path)/GlobalCaretMac"

app="dist/GlobalCaretMac.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
xcrun lipo -create "$arm_binary" "$intel_binary" -output "$app/Contents/MacOS/GlobalCaretMac"
chmod 755 "$app/Contents/MacOS/GlobalCaretMac"

plutil -lint "$app/Contents/Info.plist"
xcrun lipo -info "$app/Contents/MacOS/GlobalCaretMac"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
ditto -c -k --keepParent "$app" "dist/GlobalCaret-v${version}-macOS-universal.zip"
