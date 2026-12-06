#!/bin/sh
# 编译原生窗口 + 状态栏，装到 /Applications（没有权限就退回 ~/Applications）
set -eu
cd "$(dirname "$0")"
SDK=$(xcrun --show-sdk-path)

swiftc -O -swift-version 5 -target arm64-apple-macos13.0 -sdk "$SDK" \
    main.swift -o MusicReceiver-arm64 -framework Cocoa -framework WebKit
swiftc -O -swift-version 5 -target x86_64-apple-macos13.0 -sdk "$SDK" \
    main.swift -o MusicReceiver-x86_64 -framework Cocoa -framework WebKit 2>/dev/null || true
if [ -f MusicReceiver-x86_64 ]; then
    lipo -create MusicReceiver-arm64 MusicReceiver-x86_64 -output MusicReceiver
    rm -f MusicReceiver-arm64 MusicReceiver-x86_64
else
    mv MusicReceiver-arm64 MusicReceiver
fi

if [ -w /Applications ]; then
    APP="/Applications/TuneLink.app"
else
    APP="$HOME/Applications/TuneLink.app"
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp MusicReceiver "$APP/Contents/MacOS/MusicReceiver"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp ../dlna_renderer.py "$APP/Contents/Resources/dlna_renderer.py"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>MusicReceiver</string>
    <key>CFBundleIdentifier</key><string>local.dsh.tunelink</string>
    <key>CFBundleName</key><string>TuneLink</string>
    <key>CFBundleDisplayName</key><string>TuneLink</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.3.15</string>
    <key>CFBundleVersion</key><string>19</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSLocalNetworkUsageDescription</key><string>用于接收手机通过 DLNA 投播的音乐</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key><true/>
        <key>NSAllowsLocalNetworking</key><true/>
    </dict>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$APP" >/dev/null 2>&1
# 清掉旧位置，避免出现两个
rm -rf "$HOME/Applications/TuneLink.app"
echo "已生成：$APP"
