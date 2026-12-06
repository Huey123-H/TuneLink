#!/bin/sh
# 从已构建的 App 生成 DMG；需要先运行 app/build-app.sh
set -eu
cd "$(dirname "$0")/.."

APP="/Applications/TuneLink.app"
[ -d "$APP" ] || APP="$HOME/Applications/TuneLink.app"
[ -d "$APP" ] || { echo "找不到 TuneLink.app，先运行 sh app/build-app.sh"; exit 1; }

VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
STAGE="build/dmg"
rm -rf "$STAGE"; mkdir -p "$STAGE" dist
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/安装说明.txt" <<'TXT'
TuneLink

1. 把 TuneLink.app 拖进「应用程序」
2. 首次运行：右键 TuneLink → 打开
   （未签名/未公证，直接双击会被 Gatekeeper 拦）
   若提示已损坏：
   xattr -dr com.apple.quarantine /Applications/TuneLink.app
3. 先安装 mpv：brew install mpv
4. 手机和 Mac 连同一 Wi-Fi，在音乐 App 的「多屏互动」里选 TuneLink
TXT

OUT="dist/TuneLink-$VER.dmg"
hdiutil create -volname "TuneLink" -srcfolder "$STAGE" -ov -format UDZO "$OUT" >/dev/null
codesign --force --sign - "$OUT" 2>/dev/null || true
echo "已生成：$OUT"
