#!/bin/bash
set -e
cd "$(dirname "$0")"
# 0) 清理旧名 WeShot 的残留（改名前的老 App / 老自启），不然右上角会新老各一个
killall WeShot 2>/dev/null || true
launchctl bootout "gui/$(id -u)/com.zhu.weshot" 2>/dev/null || true
rm -rf /Applications/WeShot.app
rm -f "$HOME/Library/LaunchAgents/com.zhu.weshot.plist" "$HOME/Library/Caches/com.zhu.weshot.lock"
# 1) 先打包
./build_app.sh
# 2) 装进 /Applications（菜单栏 App 的标准位置）
rm -rf /Applications/MacShot.app
cp -R MacShot.app /Applications/MacShot.app
# 3) 兜底自启：写 LaunchAgent —— 即使 SMAppService 因未签名失败，开机也会自动拉起
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$HOME/Library/LaunchAgents/com.zhu.macshot.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>com.zhu.macshot</string>
<key>ProgramArguments</key><array><string>/Applications/MacShot.app/Contents/MacOS/MacShot</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><false/>
</dict></plist>
PLIST
launchctl bootout "gui/$(id -u)/com.zhu.macshot" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.zhu.macshot.plist" 2>/dev/null || launchctl load "$HOME/Library/LaunchAgents/com.zhu.macshot.plist"
# 4) 现在就打开 —— 图标会出现在屏幕右上方菜单栏
open /Applications/MacShot.app
echo "✅ 已安装并启动：看屏幕右上角菜单栏，应该有「📷 截图」"
echo "✅ 已设开机自启：以后开机自动出现在右上角，不用手动开"
