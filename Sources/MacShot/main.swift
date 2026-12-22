import AppKit
import Carbon
import ServiceManagement
import Darwin

// MARK: - 入口：菜单栏 App，不在 Dock 显示
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

// MARK: - AppDelegate：菜单栏 + 全局快捷键 Control+A（备用 ⌘⇧A）
final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var hotKeyRef: EventHotKeyRef?
    var hotKeyRef2: EventHotKeyRef?
    var hotKeyRef3: EventHotKeyRef?
    private var recordProcess: Process?
    private var recordURL: URL?
    private var recordItem: NSMenuItem?
    var overlay: OverlayWindow?

    private var loginItem: NSMenuItem!

    private var lockFD: Int32 = -1
    func applicationDidFinishLaunching(_ n: Notification) {
        // 单实例锁：不管从 /Applications、旧文件夹还是自启被拉起两次，只许一个活着，第二个自己退出
        let lockPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/com.zhu.macshot.lock").path
        lockFD = open(lockPath, O_CREAT | O_RDWR, 0o644)
        if lockFD < 0 || flock(lockFD, LOCK_EX | LOCK_NB) != 0 { NSApp.terminate(nil); return }
        // 菜单栏常驻：图标自动出现在屏幕右上方菜单栏，不占 Dock
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "📷 截图"
        statusItem.button?.toolTip = "MacShot 截图  Control+A"
        statusItem.isVisible = true
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "截图  Control+A", action: #selector(startCapture), keyEquivalent: ""))
        recordItem = NSMenuItem(title: "录屏  Control+R", action: #selector(toggleRecording), keyEquivalent: ""); recordItem?.target = self; menu.addItem(recordItem!)
        menu.addItem(.separator())
        loginItem = NSMenuItem(title: "开机自启", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(NSMenuItem(title: "退出 MacShot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        refreshLoginItemState()
        // 首次运行自动开启自启：以后每次开机它自己就在右上角，不用手动开
        if SMAppService.mainApp.status == .notRegistered {
            try? SMAppService.mainApp.register()
            refreshLoginItemState()
        }
        registerHotKey()
    }

    private func refreshLoginItemState() {
        // .enabled = 已自启；其余状态在菜单里显示为未勾选，点一下切换
        loginItem?.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
    }

    @objc private func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            // 不是从 .app 包里运行时 SMAppService 会失败，改走 LaunchAgent 兜底（install_app.sh 已装）
            NSSound.beep()
        }
        refreshLoginItemState()
    }

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event else { return noErr }
            var hkID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            let d = Unmanaged<AppDelegate>.fromOpaque(userData!).takeUnretainedValue()
            if hkID.id == 1 || hkID.id == 2 {
                DispatchQueue.main.async { d.startCapture() }
            } else if hkID.id == 3 {
                DispatchQueue.main.async { d.toggleRecording() }
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        // 主快捷键 Control+A，备用 ⌘⇧A : A 的 keyCode = 0
        RegisterEventHotKey(0, UInt32(controlKey), EventHotKeyID(signature: OSType(0x4D534854), id: 1), GetApplicationEventTarget(), 0, &hotKeyRef)
        RegisterEventHotKey(0, UInt32(cmdKey | shiftKey), EventHotKeyID(signature: OSType(0x4D534854), id: 2), GetApplicationEventTarget(), 0, &hotKeyRef2)
        RegisterEventHotKey(15, UInt32(controlKey), EventHotKeyID(signature: OSType(0x4D534854), id: 3), GetApplicationEventTarget(), 0, &hotKeyRef3)
    }

    @objc func startCapture() {
        if overlay != nil { return }
        guard let img = Capture.fullScreenPNG(), let screen = NSScreen.main else { NSSound.beep(); return }
        let w = OverlayWindow(screen: screen, background: img)
        w.onFinish = { [weak self] in self?.overlay = nil }
        overlay = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func toggleRecording() {
        if let proc = recordProcess, proc.isRunning {
            // 再按一次 Control+R：给 screencapture 发 SIGINT，它会收尾并保存文件
            kill(proc.processIdentifier, 2) // SIGINT
            return
        }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd-HHmmss"
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Movies/MacShot-\(fmt.string(from: Date())).mov")
        recordURL = url
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        proc.arguments = ["-v", "-k", url.path] // -v 录屏(全屏), -k 显示鼠标点击
        proc.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.recordProcess = nil
                self.statusItem.button?.title = "📷 截图"
                self.recordItem?.title = "录屏  Control+R"
                if let u = self.recordURL, FileManager.default.fileExists(atPath: u.path) {
                    NSWorkspace.shared.activateFileViewerSelecting([u])
                }
                self.recordURL = nil
            }
        }
        do {
            try proc.run()
            recordProcess = proc
            statusItem.button?.title = "⏺ 录屏中"
            recordItem?.title = "停止录屏  Control+R"
        } catch { NSSound.beep() }
    }
}

// MARK: - 抓屏：用系统 screencapture 抓冻结帧（可靠，不用自己处理多屏缩放）
enum Capture {
    static func fullScreenPNG() -> NSImage? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("macshot-\(UUID().uuidString).png")
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", url.path] // -x 无快门声
        try? p.run(); p.waitUntilExit()
        defer { try? FileManager.default.removeItem(at: url) }
        return NSImage(contentsOf: url)
    }
}

// MARK: - 标注模型
enum Tool { case none, pen, rect, arrow, text }
struct Annotation {
    var tool: Tool; var points: [NSPoint] = []; var rect: NSRect = .zero; var text: String = ""
    func draw() {
        NSColor.systemRed.setStroke(); NSColor.systemRed.setFill()
        let path = NSBezierPath(); path.lineWidth = 3; path.lineCapStyle = .round; path.lineJoinStyle = .round
        switch tool {
        case .pen where points.count > 1:
            path.move(to: points[0]); points.dropFirst().forEach { path.line(to: $0) }; path.stroke()
        case .rect:
            path.appendRect(rect); path.stroke()
        case .arrow where points.count == 2:
            let a = points[0], b = points[1]; path.move(to: a); path.line(to: b); path.stroke()
            let ang = atan2(b.y - a.y, b.x - a.x), len: CGFloat = 14
            let p1 = NSPoint(x: b.x - len * cos(ang - .pi/6), y: b.y - len * sin(ang - .pi/6))
            let p2 = NSPoint(x: b.x - len * cos(ang + .pi/6), y: b.y - len * sin(ang + .pi/6))
            let head = NSBezierPath(); head.move(to: b); head.line(to: p1); head.line(to: p2); head.close(); head.fill()
        case .text:
            (text as NSString).draw(at: points.first ?? .zero, withAttributes: [.font: NSFont.boldSystemFont(ofSize: 18), .foregroundColor: NSColor.systemRed])
        default: break
        }
    }
}

// MARK: - 全屏选区 + 标注窗口（微信截图的核心体验）
final class OverlayWindow: NSWindow {
    var onFinish: (() -> Void)?
    private let bg: NSImage
    private var dragStart: NSPoint?; private var selection: NSRect = .zero; private var selecting = true
    private var tool: Tool = .none; private var annotations: [Annotation] = []; private var current: Annotation?
    private var toolBarWindow: NSWindow?

    init(screen: NSScreen, background: NSImage) {
        bg = background
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = .screenSaver; isOpaque = true; backgroundColor = .black
        contentView = OverlayView(frame: screen.frame)
        (contentView as? OverlayView)?.owner = self
    }

    func viewDraw(_ rect: NSRect) {
        bg.draw(in: boundsRect, from: .zero, operation: .copy, fraction: 1)
        // 未选区域压暗
        NSColor.black.withAlphaComponent(0.45).setFill()
        if selection.isEmpty { boundsRect.fill() }
        else {
            for r in [NSRect(x: 0, y: 0, width: boundsRect.width, height: selection.minY),
                      NSRect(x: 0, y: selection.maxY, width: boundsRect.width, height: boundsRect.height - selection.maxY),
                      NSRect(x: 0, y: selection.minY, width: selection.minX, height: selection.height),
                      NSRect(x: selection.maxX, y: selection.minY, width: boundsRect.width - selection.maxX, height: selection.height)] { r.fill() }
            // 把选区原图画回来（清晰）
            if let cg = bg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                let scaleX = CGFloat(cg.width) / boundsRect.width, scaleY = CGFloat(cg.height) / boundsRect.height
                let src = NSRect(x: selection.minX * scaleX, y: (boundsRect.height - selection.maxY) * scaleY, width: selection.width * scaleX, height: selection.height * scaleY)
                if let crop = cg.cropping(to: src) { NSImage(cgImage: crop, size: selection.size).draw(in: selection) }
            }
            NSColor.white.setStroke(); let b = NSBezierPath(rect: selection); b.lineWidth = 1.5; b.stroke()
            let label = "\(Int(selection.width)) × \(Int(selection.height))"
            (label as NSString).draw(at: NSPoint(x: selection.minX, y: selection.maxY + 6), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white, .backgroundColor: NSColor.black.withAlphaComponent(0.6)])
        }
        annotations.forEach { $0.draw() }; current?.draw()
    }
    var boundsRect: NSRect { contentView?.bounds ?? frame }

    func mouseDown(at p: NSPoint) {
        if selecting { dragStart = p; selection = NSRect(origin: p, size: .zero) }
        else if !selection.isEmpty && selection.contains(p) {
            if tool == .text {
                let alert = NSAlert(); alert.messageText = "输入文字"; alert.addButton(withTitle: "确定"); alert.addButton(withTitle: "取消")
                let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24)); alert.accessoryView = field
                if alert.runModal() == .alertFirstButtonReturn && !field.stringValue.isEmpty {
                    annotations.append(Annotation(tool: .text, points: [p], text: field.stringValue)); contentView?.needsDisplay = true
                }
            } else if tool != .none { current = Annotation(tool: tool, points: [p], rect: NSRect(origin: p, size: .zero)) }
        }
    }
    func mouseDragged(at p: NSPoint) {
        if selecting, let s = dragStart { selection = NSRect(x: min(s.x, p.x), y: min(s.y, p.y), width: abs(p.x - s.x), height: abs(p.y - s.y)) }
        else if var c = current {
            if c.tool == .pen { c.points.append(p) }
            else if c.tool == .rect { let o = c.points[0]; c.rect = NSRect(x: min(o.x, p.x), y: min(o.y, p.y), width: abs(p.x - o.x), height: abs(p.y - o.y)) }
            else if c.tool == .arrow { c.points = [c.points[0], p] }
            current = c
        }
        contentView?.needsDisplay = true
    }
    func mouseUp() {
        if selecting {
            selecting = false
            if selection.width < 10 || selection.height < 10 { closeAll(); return }
            showToolbar()
        } else if let c = current { annotations.append(c); current = nil }
        contentView?.needsDisplay = true
    }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { closeAll() } } // Esc

    private func showToolbar() {
        let bar = NSPanel(contentRect: NSRect(x: selection.minX, y: max(selection.minY - 44, 8), width: 520, height: 36), styleMask: [.borderless], backing: .buffered, defer: false)
        bar.level = .screenSaver + 1; bar.backgroundColor = NSColor(white: 0.15, alpha: 0.95)
        let stack = NSStackView(frame: NSRect(x: 8, y: 4, width: 504, height: 28)); stack.spacing = 6
        func btn(_ t: String, _ a: Selector) -> NSButton { let b = NSButton(title: t, target: self, action: a); b.bezelStyle = .rounded; b.font = .systemFont(ofSize: 12); return b }
        stack.addArrangedSubview(btn("✏️ 画笔", #selector(setPen))); stack.addArrangedSubview(btn("⬜ 矩形", #selector(setRect)))
        stack.addArrangedSubview(btn("➡️ 箭头", #selector(setArrow))); stack.addArrangedSubview(btn("T 文字", #selector(setText)))
        stack.addArrangedSubview(btn("↩️ 撤销", #selector(undo))); stack.addArrangedSubview(btn("📌 钉图", #selector(pin)))
        stack.addArrangedSubview(btn("💾 保存", #selector(save))); stack.addArrangedSubview(btn("✕ 取消", #selector(cancel)))
        stack.addArrangedSubview(btn("✓ 完成", #selector(done)))
        bar.contentView?.addSubview(stack); toolBarWindow = bar; bar.makeKeyAndOrderFront(nil)
    }
    @objc func setPen(){ tool = .pen }; @objc func setRect(){ tool = .rect }; @objc func setArrow(){ tool = .arrow }; @objc func setText(){ tool = .text }
    @objc func undo(){ if !annotations.isEmpty { annotations.removeLast(); contentView?.needsDisplay = true } }
    @objc func cancel(){ closeAll() }
    @objc func done(){ copyToClipboard(render()); closeAll() }
    @objc func save(){
        guard let img = render(), let data = img.tiffRepresentation, let rep = NSBitmapImageRep(data: data), let png = rep.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel(); let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd-HHmmss"; panel.nameFieldStringValue = "MacShot-\(fmt.string(from: Date())).png"; panel.allowedContentTypes = [.png]
        if panel.runModal() == .OK, let url = panel.url { try? png.write(to: url) }
        closeAll()
    }
    @objc func pin(){
        guard let img = render() else { return }
        let w = NSWindow(contentRect: NSRect(origin: NSEvent.mouseLocation, size: img.size.fitted(max: 600)), styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        w.level = .floating; w.isMovableByWindowBackground = true; w.contentView = NSImageView(image: img); w.contentView?.wantsLayer = true
        let menu = NSMenu(); menu.addItem(NSMenuItem(title: "关闭钉图 (双击也可)", action: #selector(NSWindow.close), keyEquivalent: ""))
        w.contentView?.menu = menu; w.makeKeyAndOrderFront(nil)
        // 双击关闭
        let click = NSClickGestureRecognizer(target: w, action: #selector(NSWindow.close)); click.numberOfClicksRequired = 2; w.contentView?.addGestureRecognizer(click)
        closeAll(keepPin: true)
    }
    private func copyToClipboard(_ img: NSImage?) { guard let img else { return }; NSPasteboard.general.clearContents(); NSPasteboard.general.writeObjects([img]) }
    func render() -> NSImage? {
        guard !selection.isEmpty else { return nil }
        let out = NSImage(size: selection.size); out.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        // 背景裁剪：与 viewDraw 同一套 CG 坐标换算，避免上下翻转
        if let cg = bg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let scaleX = CGFloat(cg.width) / boundsRect.width, scaleY = CGFloat(cg.height) / boundsRect.height
            let src = NSRect(x: selection.minX * scaleX, y: (boundsRect.height - selection.maxY) * scaleY, width: selection.width * scaleX, height: selection.height * scaleY)
            if let crop = cg.cropping(to: src) { NSImage(cgImage: crop, size: selection.size).draw(in: NSRect(origin: .zero, size: selection.size)) }
        }
        // 标注平移到选区坐标
        NSGraphicsContext.current?.cgContext.translateBy(x: -selection.minX, y: -selection.minY)
        annotations.forEach { $0.draw() }
        out.unlockFocus(); return out
    }
    func closeAll(keepPin: Bool = false) { toolBarWindow?.close(); toolBarWindow = nil; close(); onFinish?() }
}

final class OverlayView: NSView {
    weak var owner: OverlayWindow?
    override func draw(_ r: NSRect) { owner?.viewDraw(r) }
    override func mouseDown(with e: NSEvent) { owner?.mouseDown(at: convert(e.locationInWindow, from: nil)) }
    override func mouseDragged(with e: NSEvent) { owner?.mouseDragged(at: convert(e.locationInWindow, from: nil)) }
    override func mouseUp(with e: NSEvent) { owner?.mouseUp() }
    override var acceptsFirstResponder: Bool { true }
}
extension NSSize { func fitted(max m: CGFloat) -> NSSize { let s = min(1, m / max(width, height)); return NSSize(width: width * s, height: height * s) } }
