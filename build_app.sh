#!/bin/bash
set -e
cd "$(dirname "$0")"
swift build -c release
APP="WeShot.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/WeShot "$APP/Contents/MacOS/WeShot"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>WeShot</string>
<key>CFBundleIdentifier</key><string>com.zhu.weshot</string>
<key>CFBundleVersion</key><string>1.0</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleExecutable</key><string>WeShot</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSScreenCaptureUsageDescription</key><string>WeShot 需要屏幕录制权限来截图</string>
</dict></plist>
PLIST
echo "✅ 已生成 $APP —— 双击运行，或拖进 /Applications"
echo "⚠️ 首次运行：系统设置 → 隐私与安全性 → 屏幕录制 → 打开 WeShot 开关，然后重启 App"
