#!/bin/zsh
# Builds "Room Live Wallpaper.app" next to this file. Needs Apple's command line tools (xcode-select --install).
set -e
cd "${0:A:h}"
APP="Room Live Wallpaper.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Room.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.pages.karan2026.room-live-wallpaper</string>
<key>CFBundleName</key><string>Room Live Wallpaper</string>
<key>CFBundleExecutable</key><string>Room</string>
<key>CFBundleIconFile</key><string>Room</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleVersion</key><string>3</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>CFBundleShortVersionString</key><string>1.2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
swiftc -Osize -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 Room.swift -o "$APP/Contents/MacOS/Room"
strip -x "$APP/Contents/MacOS/Room"
codesign --force --sign - "$APP"
echo "Built Room Live Wallpaper.app"
