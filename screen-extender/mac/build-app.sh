#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

APP="build/ScreenExtender.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS"
cp "$BIN/ScreenExtender" "$APP/Contents/MacOS/ScreenExtender"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>ScreenExtender</string>
  <key>CFBundleDisplayName</key><string>Screen Extender</string>
  <key>CFBundleIdentifier</key><string>com.screenextender.app</string>
  <key>CFBundleExecutable</key><string>ScreenExtender</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSLocalNetworkUsageDescription</key><string>Finds your Raspberry Pi screen on the local network.</string>
  <key>NSBonjourServices</key><array><string>_macscreen._tcp</string></array>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
(cd build && ditto -c -k --keepParent ScreenExtender.app ScreenExtender.zip)
echo "Built $APP"
