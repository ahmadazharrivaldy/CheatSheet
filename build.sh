#!/bin/bash
# Builds CheatSheet.dmg from Sources/*.swift (needs Xcode or the Command Line Tools, macOS 14+, Apple Silicon)
set -e
cd "$(dirname "$0")"

DMG="CheatSheet.dmg"

# The .app is assembled in a temporary folder, which becomes the content of the disk image
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/CheatSheet.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$APP/Contents/MacOS/CheatSheet"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc code signature (no Apple Developer account needed)
codesign --force --sign - "$APP"

ln -s /Applications "$STAGE/Applications"
hdiutil create -volname CheatSheet -srcfolder "$STAGE" -format UDZO -ov "$DMG"
echo "Done: $DMG"
