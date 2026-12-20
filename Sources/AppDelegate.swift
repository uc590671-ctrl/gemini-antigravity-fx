import AppKit

enum AppLauncher {
    @MainActor
    static func launchAndPlay(_ mode: FXMode) {
        FXLaunchMonitor.shared.markPlayed(mode)
        FXOverlayController.shared.play(mode: mode)

        let path = mode == .gemini ? "/Applications/Gemini.app" : "/Applications/Antigravity.app"
        let url = URL(fileURLWithPath: path)
        if FileManager.default.fileExists(atPath: path) {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: cfg)
        }
    }
}

@MainActor
final class FXLaunchMonitor {
    static let shared = FXLaunchMonitor()

    private var lastTriggerTime: [FXMode: CFTimeInterval] = [:]
    private var lastActivateTime: [FXMode: CFTimeInterval] = [:]
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return }
        let wsnc = NSWorkspace.shared.notificationCenter

        let o1 = wsnc.addObserver(forName: NSWorkspace.willLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bid = app?.bundleIdentifier
            let name = app?.localizedName
            MainActor.assumeIsolated { self?.handleLaunchEvent(bundleID: bid, appName: name) }
        }
        let o2 = wsnc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bid = app?.bundleIdentifier
            let name = app?.localizedName
            MainActor.assumeIsolated { self?.handleLaunchEvent(bundleID: bid, appName: name) }
        }
        let o3 = wsnc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bid = app?.bundleIdentifier
            let name = app?.localizedName
            MainActor.assumeIsolated { self?.handleActivateEvent(bundleID: bid, appName: name) }
        }
        observers = [o1, o2, o3]
    }

    func markPlayed(_ mode: FXMode) {
        let now = CACurrentMediaTime()
        lastTriggerTime[mode] = now
        lastActivateTime[mode] = now
    }

    private func classify(bundleID: String?, appName: String?) -> FXMode? {
        if let bid = bundleID?.lowercased() {
            if bid == "com.dede.gemini-antigravity-fx" { return nil }
            if bid == "com.google.geminimacos" || bid == "com.google.gemini" { return .gemini }
            if bid == "com.google.antigravity" || bid == "com.google.antigravity-ide" { return .antigravity }
        }
        if let name = appName?.lowercased() {
            if name.contains("fx") { return nil }
            if name == "gemini" { return .gemini }
            if name == "antigravity" || name == "antigravity ide" { return .antigravity }
        }
        return nil
    }

    private func handleLaunchEvent(bundleID: String?, appName: String?) {
        guard FXSettings.shared.autoTrigger,
              let mode = classify(bundleID: bundleID, appName: appName) else { return }
        let now = CACurrentMediaTime()
        if let prev = lastTriggerTime[mode], now - prev < 4.5 { return }
        markPlayed(mode)
        FXOverlayController.shared.play(mode: mode)
    }

    private func handleActivateEvent(bundleID: String?, appName: String?) {
        guard FXSettings.shared.autoTrigger,
              FXSettings.shared.triggerOnUnhide,
              let mode = classify(bundleID: bundleID, appName: appName) else { return }
        let now = CACurrentMediaTime()
        if let prevLaunch = lastTriggerTime[mode], now - prevLaunch < 5.0 { return }
        if let prevAct = lastActivateTime[mode], now - prevAct < 15.0 { return }
        lastActivateTime[mode] = now
        FXOverlayController.shared.play(mode: mode)
    }
}

@MainActor
final class FXAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let silentStart: Bool
    private let bootHello: Bool
    private let previewMode: FXMode?
    private static let reopenNotification = Notification.Name("com.dede.gemini-antigravity-fx.showPanel")

    init(silentStart: Bool, bootHello: Bool, previewMode: FXMode?) {
        self.silentStart = silentStart
        self.bootHello = bootHello
        self.previewMode = previewMode
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = FXMetalResources.shared

        if let mode = previewMode {
            NSApp.setActivationPolicy(.accessory)
            FXOverlayController.shared.play(mode: mode) {
                NSApp.terminate(nil)
            }
            return
        }

        if let myBid = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: myBid)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if !others.isEmpty {
                DistributedNotificationCenter.default().post(name: Self.reopenNotification, object: nil)
                NSApp.terminate(nil)
                return
            }
        }

        NSApp.setActivationPolicy(.accessory)
        setupMenuBar()
        FXLaunchMonitor.shared.start()

        DistributedNotificationCenter.default().addObserver(
            forName: Self.reopenNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                FXControlPanelController.shared.showPanel()
            }
        }

        if bootHello && FXSettings.shared.helloOnLogin {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                FXOverlayController.shared.play(mode: .hello)
            }
        }

        if !silentStart {
            FXControlPanelController.shared.showPanel()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        FXControlPanelController.shared.showPanel()
        return true
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = makeMenuBarTemplateIcon()
            button.toolTip = "Gemini & Antigravity 启动特效 · hello, Dede"
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = FXSettings.shared

        let header = NSMenuItem(
            title: s.autoTrigger ? "● 正在监听 Gemini & Antigravity · hello, Dede" : "○ 自动监听已暂停",
            action: nil,
            keyEquivalent: ""
        )
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let pGem = NSMenuItem(title: "✨ 预览 Gemini + hello, Dede", action: #selector(menuPreviewGemini), keyEquivalent: "1")
        pGem.target = self
        menu.addItem(pGem)

        let pAG = NSMenuItem(title: "🚀 预览 Antigravity + hello, Dede", action: #selector(menuPreviewAG), keyEquivalent: "2")
        pAG.target = self
        menu.addItem(pAG)

        let pHello = NSMenuItem(title: "✍️ 预览 Apple 风格「hello, Dede」", action: #selector(menuPreviewHello), keyEquivalent: "3")
        pHello.target = self
        menu.addItem(pHello)

        menu.addItem(.separator())

        let oGem = NSMenuItem(title: "打开 Gemini（伴随特效）", action: #selector(menuLaunchGemini), keyEquivalent: "")
        oGem.target = self
        menu.addItem(oGem)

        let oAG = NSMenuItem(title: "打开 Antigravity（伴随特效）", action: #selector(menuLaunchAG), keyEquivalent: "")
        oAG.target = self
        menu.addItem(oAG)

        menu.addItem(.separator())

        let autoItem = NSMenuItem(title: "监听打开自动触发特效", action: #selector(menuToggleAuto), keyEquivalent: "")
        autoItem.target = self
        autoItem.state = s.autoTrigger ? .on : .off
        menu.addItem(autoItem)

        let helloItem = NSMenuItem(title: "同步手写「hello, Dede」", action: #selector(menuToggleHello), keyEquivalent: "")
        helloItem.target = self
        helloItem.state = s.showHelloCalligraphy ? .on : .off
        menu.addItem(helloItem)

        let dimItem = NSMenuItem(title: "柔光微暗背景聚焦", action: #selector(menuToggleDim), keyEquivalent: "")
        dimItem.target = self
        dimItem.state = s.focusDim ? .on : .off
        menu.addItem(dimItem)

        let loginItem = NSMenuItem(title: "开机自动静默驻留", action: #selector(menuToggleLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = s.launchAtLogin ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let panelItem = NSMenuItem(title: "打开预览与控制面板...", action: #selector(menuOpenPanel), keyEquivalent: ",")
        panelItem.target = self
        menu.addItem(panelItem)

        let quitItem = NSMenuItem(title: "退出特效监听", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func makeMenuBarTemplateIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()

            let arch = NSBezierPath()
            arch.move(to: NSPoint(x: 2.2, y: 3.0))
            arch.curve(to: NSPoint(x: 7.4, y: 12.2),
                       controlPoint1: NSPoint(x: 4.5, y: 6.2),
                       controlPoint2: NSPoint(x: 5.5, y: 12.2))
            arch.curve(to: NSPoint(x: 12.6, y: 3.0),
                       controlPoint1: NSPoint(x: 9.3, y: 12.2),
                       controlPoint2: NSPoint(x: 10.3, y: 6.2))
            arch.lineWidth = 2.0
            arch.lineCapStyle = .round
            arch.stroke()

            let cx: CGFloat = 13.5, cy: CGFloat = 13.2, r: CGFloat = 3.9, c: CGFloat = 0.85
            let star = NSBezierPath()
            star.move(to: NSPoint(x: cx, y: cy + r))
            star.curve(to: NSPoint(x: cx + r, y: cy), controlPoint1: NSPoint(x: cx + c, y: cy + c), controlPoint2: NSPoint(x: cx + c, y: cy + c))
            star.curve(to: NSPoint(x: cx, y: cy - r), controlPoint1: NSPoint(x: cx + c, y: cy - c), controlPoint2: NSPoint(x: cx + c, y: cy - c))
            star.curve(to: NSPoint(x: cx - r, y: cy), controlPoint1: NSPoint(x: cx - c, y: cy - c), controlPoint2: NSPoint(x: cx - c, y: cy - c))
            star.curve(to: NSPoint(x: cx, y: cy + r), controlPoint1: NSPoint(x: cx - c, y: cy + c), controlPoint2: NSPoint(x: cx - c, y: cy + c))
            star.close()
            star.fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    @objc private func menuPreviewGemini() { FXOverlayController.shared.play(mode: .gemini) }
    @objc private func menuPreviewAG() { FXOverlayController.shared.play(mode: .antigravity) }
    @objc private func menuPreviewHello() { FXOverlayController.shared.play(mode: .hello) }
    @objc private func menuLaunchGemini() { AppLauncher.launchAndPlay(.gemini) }
    @objc private func menuLaunchAG() { AppLauncher.launchAndPlay(.antigravity) }
    @objc private func menuToggleAuto() { FXSettings.shared.autoTrigger.toggle() }
    @objc private func menuToggleHello() { FXSettings.shared.showHelloCalligraphy.toggle() }
    @objc private func menuToggleDim() { FXSettings.shared.focusDim.toggle() }
    @objc private func menuToggleLogin() { FXSettings.shared.launchAtLogin.toggle() }
    @objc private func menuOpenPanel() { FXControlPanelController.shared.showPanel() }
    @objc private func menuQuit() { NSApp.terminate(nil) }
}
