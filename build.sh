#!/bin/bash
# Builds CheatSheet.app from Sources/*.swift (needs Xcode or the Command Line Tools, macOS 14+, Apple Silicon)
set -e
cd "$(dirname "$0")"

APP="CheatSheet.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$APP/Contents/MacOS/CheatSheet"
cp Info.plist "$APP/Contents/Info.plist"

# Ad-hoc code signature (no Apple Developer account needed)
codesign --force --sign - "$APP"
echo "Done: $APP"
