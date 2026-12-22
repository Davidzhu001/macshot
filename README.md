# MacShot — 类微信截图（macOS）

关掉微信也能截图。不依赖微信，菜单栏常驻，快捷键唤出。

## 功能（对标微信截图）
- **Option + A（Alt+A）** 全局快捷键（备用 ⌘+Shift+A）
- **Control + R 录屏**：按一次开始全屏录屏（右上角变 ⏺ 录屏中），再按一次 Control+R 停止，视频自动存到 `~/Movies/MacShot-日期时间.mov` 并在访达中选中，随时截图（也可点菜单栏「📷 截图」）
- 拖拽选区，选区外压暗，左上角显示尺寸 `宽 × 高`
- 选完出工具栏：✏️ 画笔 / ⬜ 矩形 / ➡️ 箭头 / T 文字 / ↩️ 撤销
- **✓ 完成** = 复制到剪贴板（直接 ⌘V 粘到任何地方，和微信一样）
- 💾 保存为 PNG、📌 钉图（图浮在屏幕上，双击/右键关闭）、✕ 取消、Esc 取消

## 在你的 Mac 上安装（约 1 分钟，装完自动在右上角）
```bash
cd macshot
chmod +x build_app.sh install_app.sh
./install_app.sh
```
装完效果：
- 图标 **📷 截图** 自动出现在屏幕**右上方菜单栏**，不占 Dock
- **开机自启**已打开：以后每次开机它自己就在右上角，不用手动开，也不用开微信
- 菜单里有「开机自启」开关（带 ✓ 就是已开启），点一下可关/开
- 自启走双保险：系统 SMAppService 登录项 + `~/Library/LaunchAgents/com.zhu.macshot.plist` 兜底

只想临时跑一次、不装：`./build_app.sh && open MacShot.app`
不需要 Xcode 完整工程，Swift Package 即可（需要 Xcode Command Line Tools，`xcode-select --install`）。

## 首次授权（macOS 强制，只做一次）
系统设置 → 隐私与安全性 → **屏幕录制** → 把 MacShot 打开 → 退出重开 MacShot。
不给这个权限，抓到的会是空白桌面 —— 这是 macOS 的规定，不是 bug。

## 已知边界（v1）
- 只截主显示器；多屏/Retina 缩放下选区裁剪已按像素比例换算，但多屏先用主屏
- 文字标注是弹窗输入（不是选区内直接打字），马赛克还没做 —— 要加跟我说，下一版补
- 未签名 App：首次打开若被拦，右键 → 打开

## 文件
- `Sources/MacShot/main.swift` — 全部代码（单文件，约 200 行，好改）
- `build_app.sh` — 打包成 MacShot.app
