#!/bin/zsh
# Builds Room.app next to this file. Needs Apple's command line tools (xcode-select --install).
set -e
cd "${0:A:h}"
mkdir -p Room.app/Contents/MacOS Room.app/Contents/Resources
cp Room.icns Room.app/Contents/Resources/
cat > Room.app/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.pages.karan2026.room</string>
<key>CFBundleName</key><string>Room</string>
<key>CFBundleExecutable</key><string>Room</string>
<key>CFBundleIconFile</key><string>Room</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
swiftc -Osize -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 Room.swift -o Room.app/Contents/MacOS/Room
strip -x Room.app/Contents/MacOS/Room
codesign --force --sign - Room.app
echo "Built Room.app"
