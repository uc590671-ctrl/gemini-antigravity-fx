import AppKit

/// Sleek frosted-glass macOS desktop preview & configuration panel accessible from the menu bar.
@MainActor
final class FXControlPanelController: NSWindowController, NSTextFieldDelegate {
    static let shared = FXControlPanelController()

    private var autoTriggerSwitch: NSSwitch!
    private var helloSwitch: NSSwitch!
    private var unhideSwitch: NSSwitch!
    private var focusDimSwitch: NSSwitch!
    private var loginSwitch: NSSwitch!
    private var bootHelloSwitch: NSSwitch!
    private var statusDot: NSView!
    private var statusLabel: NSTextField!
    private var styleSwitch: NSSegmentedControl!
    private let greetingField = NSTextField()
    private var editingGreeting = false
    private var descriptions = [NSTextField]()
    private var thumbnails = [NSImageView]()
    private var currentStyle: Bool?

    private init() {
        let width: CGFloat = 736
        let height: CGFloat = 660
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "棱光 · 应用启动特效"
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.center()
        panel.appearance = NSAppearance(named: .darkAqua)

        super.init(window: panel)
        buildUI(width: width, height: height)
        refreshState()

        NotificationCenter.default.addObserver(
            forName: FXSettings.changedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshState()
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func showPanel() {
        refreshState()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildUI(width: CGFloat, height: CGFloat) {
        let root = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        root.material = .hudWindow
        root.blendingMode = .behindWindow
        root.state = .active
        root.wantsLayer = true
        root.layer?.cornerRadius = 18
        root.layer?.masksToBounds = true
        root.layer?.borderWidth = 1
        root.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        window?.contentView = root

        // Header
        let titleLabel = makeLabel("应用启动特效", size: 20, weight: .semibold, color: .white)
        titleLabel.frame = NSRect(x: 24, y: height - 50, width: width - 48, height: 26)
        root.addSubview(titleLabel)

        styleSwitch = NSSegmentedControl(labels: ["棱光", "原版"], trackingMode: .selectOne, target: self, action: #selector(selectStyle))
        styleSwitch.frame = NSRect(x: width - 172, y: height - 64, width: 150, height: 30)
        styleSwitch.setWidth(70, forSegment: 0)
        styleSwitch.setWidth(70, forSegment: 1)
        styleSwitch.setAccessibilityLabel("启动特效风格")
        root.addSubview(styleSwitch)
        let pill = NSView(frame: NSRect(x: 24, y: height - 76, width: 300, height: 22))
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 11
        pill.layer?.backgroundColor = NSColor.clear.cgColor
        root.addSubview(pill)

        statusDot = NSView(frame: NSRect(x: 1, y: 7, width: 8, height: 8))
        statusDot.wantsLayer = true
        statusDot.layer?.cornerRadius = 4
        pill.addSubview(statusDot)

        statusLabel = makeLabel("", size: 11.5, weight: .medium, color: NSColor.white.withAlphaComponent(0.86))
        statusLabel.frame = NSRect(x: 15, y: 3, width: 280, height: 16)
        pill.addSubview(statusLabel)

        // App effect cards
        let cardW: CGFloat = (width - 24 * 2 - 28) / 3
        let cardH: CGFloat = 193
        let cardY: CGFloat = height - 78 - 14 - cardH

        root.addSubview(makeAppCard(
            frame: NSRect(x: 24, y: cardY, width: cardW, height: cardH),
            title: "Gemini",
            accent: NSColor(calibratedRed: 0.66, green: 0.66, blue: 1.0, alpha: 1.0),
            previewAction: #selector(previewGemini),
            launchAction: #selector(launchGemini)
        ))

        root.addSubview(makeAppCard(
            frame: NSRect(x: 24 + cardW + 14, y: cardY, width: cardW, height: cardH),
            title: "Antigravity",
            accent: NSColor(calibratedRed: 0.45, green: 0.76, blue: 1.0, alpha: 1.0),
            previewAction: #selector(previewAntigravity),
            launchAction: #selector(launchAntigravity)
        ))

        root.addSubview(makeAppCard(
            frame: NSRect(x: 24 + (cardW + 14) * 2, y: cardY, width: cardW, height: cardH),
            title: "ChatGPT",
            accent: NSColor(calibratedRed: 0.44, green: 0.91, blue: 0.81, alpha: 1.0),
            previewAction: #selector(previewChatGPT),
            launchAction: #selector(launchChatGPT)
        ))

        // One shared greeting for the launch and login animations.
        let helloBannerH: CGFloat = 78
        let helloBannerY: CGFloat = cardY - 12 - helloBannerH
        let banner = NSView(frame: NSRect(x: 24, y: helloBannerY, width: width - 48, height: helloBannerH))
        banner.wantsLayer = true
        banner.layer?.cornerRadius = 14
        banner.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.07).cgColor
        banner.layer?.borderWidth = 1
        banner.layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        root.addSubview(banner)

        let title = makeLabel("问候语", size: 13, weight: .semibold, color: .white)
        title.frame = NSRect(x: 16, y: 46, width: 58, height: 19)
        banner.addSubview(title)
        let hint = makeLabel("用于应用启动和登录动画，修改后自动保存", size: 11, weight: .regular,
                             color: NSColor.white.withAlphaComponent(0.65))
        hint.frame = NSRect(x: 73, y: 47, width: 405, height: 16)
        banner.addSubview(hint)

        greetingField.frame = NSRect(x: 16, y: 12, width: banner.frame.width - 260, height: 27)
        greetingField.placeholderString = GreetingText.original
        greetingField.bezelStyle = .roundedBezel
        greetingField.font = .systemFont(ofSize: 14)
        greetingField.usesSingleLineMode = true
        greetingField.lineBreakMode = .byTruncatingTail
        greetingField.isAutomaticTextCompletionEnabled = false
        greetingField.setAccessibilityLabel("问候语")
        greetingField.delegate = self
        greetingField.target = self
        greetingField.action = #selector(commitGreeting)
        banner.addSubview(greetingField)

        let reset = NSButton(title: "恢复默认", target: self, action: #selector(restoreGreeting))
        reset.bezelStyle = .rounded
        reset.frame = NSRect(x: banner.frame.width - 234, y: 10, width: 92, height: 30)
        banner.addSubview(reset)

        let preview = NSButton(title: "预览登录问候", target: self, action: #selector(previewHello))
        preview.bezelStyle = .rounded
        preview.frame = NSRect(x: banner.frame.width - 138, y: 10, width: 124, height: 30)
        banner.addSubview(preview)

        // Settings Group
        let settingsY: CGFloat = 18
        let settingsH: CGFloat = helloBannerY - 12 - settingsY
        let settingsBox = NSView(frame: NSRect(x: 24, y: settingsY, width: width - 48, height: settingsH))
        settingsBox.wantsLayer = true
        settingsBox.layer?.cornerRadius = 14
        settingsBox.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.055).cgColor
        settingsBox.layer?.borderWidth = 1
        settingsBox.layer?.borderColor = NSColor.white.withAlphaComponent(0.08).cgColor
        root.addSubview(settingsBox)

        let rows: [(String, String, Selector, (NSSwitch) -> Void)] = [
            ("应用启动时播放", "适用于 Gemini、Antigravity、Antigravity IDE 和 ChatGPT", #selector(toggleAutoTrigger), { self.autoTriggerSwitch = $0 }),
            ("在图标下方显示问候语", "关闭后只播放图标动画", #selector(toggleHello), { self.helloSwitch = $0 }),
            ("切回应用时重播", "两次切回重播至少间隔 15 秒", #selector(toggleUnhide), { self.unhideSwitch = $0 }),
            ("轻微调暗背景", "让图标在明亮的窗口上更清晰", #selector(toggleFocusDim), { self.focusDimSwitch = $0 }),
            ("登录时启动", "登录 Mac 后在菜单栏运行", #selector(toggleLogin), { self.loginSwitch = $0 }),
            ("登录时播放问候语", "搭配「登录时启动」使用，在桌面播放一次", #selector(toggleBootHello), { self.bootHelloSwitch = $0 })
        ]

        let rowH = settingsH / CGFloat(rows.count)
        for (idx, row) in rows.enumerated() {
            let y = settingsH - CGFloat(idx + 1) * rowH
            if idx > 0 {
                let div = NSView(frame: NSRect(x: 16, y: y + rowH - 0.5, width: settingsBox.frame.width - 32, height: 0.5))
                div.wantsLayer = true
                div.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
                settingsBox.addSubview(div)
            }

            let tLbl = makeLabel(row.0, size: 12.5, weight: .medium, color: .white)
            tLbl.frame = NSRect(x: 16, y: y + rowH * 0.48, width: 410, height: 16)
            settingsBox.addSubview(tLbl)

            let sLbl = makeLabel(row.1, size: 11, weight: .regular, color: NSColor.white.withAlphaComponent(0.55))
            sLbl.frame = NSRect(x: 16, y: y + rowH * 0.10, width: 410, height: 14)
            settingsBox.addSubview(sLbl)

            let sw = NSSwitch()
            sw.controlSize = .small
            sw.target = self
            sw.action = row.2
            sw.sizeToFit()
            sw.frame.origin = NSPoint(x: settingsBox.frame.width - sw.frame.width - 16,
                                      y: y + (rowH - sw.frame.height) * 0.5)
            settingsBox.addSubview(sw)
            row.3(sw)
        }
    }

    private func makeAppCard(
        frame: NSRect,
        title: String,
        accent: NSColor,
        previewAction: Selector,
        launchAction: Selector
    ) -> NSView {
        let card = NSView(frame: frame)
        card.wantsLayer = true
        card.layer?.cornerRadius = 15
        card.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.07).cgColor
        card.layer?.borderWidth = 1
        card.layer?.borderColor = accent.withAlphaComponent(0.32).cgColor

        let imgView = NSImageView(frame: NSRect(x: 0, y: frame.height - 92, width: frame.width, height: 92))
        imgView.imageScaling = .scaleProportionallyUpOrDown
        thumbnails.append(imgView)
        card.addSubview(imgView)

        let nameLbl = makeLabel(title, size: 15, weight: .semibold, color: .white)
        nameLbl.alignment = .center
        nameLbl.frame = NSRect(x: 12, y: frame.height - 111, width: frame.width - 24, height: 20)
        card.addSubview(nameLbl)

        let descLbl = makeLabel("", size: 11, weight: .regular, color: NSColor.white.withAlphaComponent(0.65))
        descriptions.append(descLbl)
        descLbl.alignment = .center
        descLbl.frame = NSRect(x: 10, y: frame.height - 129, width: frame.width - 20, height: 15)
        card.addSubview(descLbl)

        let prevBtn = NSButton(title: "预览动画", target: self, action: previewAction)
        prevBtn.bezelStyle = .rounded
        prevBtn.contentTintColor = accent
        prevBtn.frame = NSRect(x: 16, y: 34, width: frame.width - 32, height: 26)
        card.addSubview(prevBtn)

        let launchBtn = NSButton(title: "打开 \(title)", target: self, action: launchAction)
        launchBtn.bezelStyle = .inline
        launchBtn.isBordered = false
        launchBtn.font = NSFont.systemFont(ofSize: 11.2, weight: .medium)
        launchBtn.contentTintColor = NSColor.white.withAlphaComponent(0.75)
        launchBtn.frame = NSRect(x: 16, y: 9, width: frame.width - 32, height: 20)
        card.addSubview(launchBtn)

        return card
    }

    private func makeLabel(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) -> NSTextField {
        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: size, weight: weight)
        lbl.textColor = color
        lbl.lineBreakMode = .byTruncatingTail
        return lbl
    }

    private func refreshState() {
        let s = FXSettings.shared
        if !editingGreeting { greetingField.stringValue = s.greeting }
        styleSwitch.selectedSegment = s.classic ? 1 : 0
        if currentStyle != s.classic {
            currentStyle = s.classic
            descriptions[0].stringValue = s.classic ? "四色星芒" : "星光汇聚，折射成形"
            descriptions[1].stringValue = s.classic ? "反重力光环" : "光弧托起，悬浮渐隐"
            descriptions[2].stringValue = s.classic ? "彩色星尘环绕" : "六束银光，交织成结"
            for (i, mode) in [FXMode.gemini, .antigravity, .chatGPT].enumerated() {
                let key = mode.assetPrefix + (s.classic ? "_classic" : "_prism") + ".png"
                thumbnails[i].image = NSImage(contentsOf: FXMetalResources.locateAsset(key))
            }
        }
        autoTriggerSwitch.state = s.autoTrigger ? .on : .off
        helloSwitch.state = s.showHelloCalligraphy ? .on : .off
        unhideSwitch.state = s.triggerOnUnhide ? .on : .off
        focusDimSwitch.state = s.focusDim ? .on : .off
        loginSwitch.state = s.launchAtLogin ? .on : .off
        bootHelloSwitch.state = s.helloOnLogin ? .on : .off

        if s.autoTrigger {
            statusDot.layer?.backgroundColor = NSColor(calibratedRed: 0.22, green: 0.86, blue: 0.48, alpha: 1.0).cgColor
            statusLabel.stringValue = "正在监听应用启动"
        } else {
            statusDot.layer?.backgroundColor = NSColor(calibratedRed: 1.0, green: 0.65, blue: 0.2, alpha: 1.0).cgColor
            statusLabel.stringValue = "已暂停监听，仍可预览"
        }
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        editingGreeting = true
    }

    func controlTextDidChange(_ notification: Notification) {
        // Do not replace the field contents or save phonetic input during IME composition.
        guard (greetingField.currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
        editingGreeting = true
        FXSettings.shared.greeting = greetingField.stringValue
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        editingGreeting = false
        saveGreeting()
    }

    private func saveGreeting() {
        let text = GreetingText.normalized(greetingField.stringValue)
        if greetingField.stringValue != text { greetingField.stringValue = text }
        FXSettings.shared.greeting = text
    }

    @objc private func commitGreeting() {
        if window?.firstResponder === greetingField.currentEditor() {
            window?.makeFirstResponder(nil)
        }
        saveGreeting()
    }

    @objc private func restoreGreeting() {
        window?.makeFirstResponder(nil)
        greetingField.stringValue = GreetingText.original
        saveGreeting()
    }

    private func preview(_ mode: FXMode) {
        commitGreeting()
        window?.orderOut(nil)
        FXOverlayController.shared.play(mode: mode) { [weak self] in
            self?.window?.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func previewGemini() { preview(.gemini) }
    @objc private func previewAntigravity() { preview(.antigravity) }
    @objc private func previewChatGPT() { preview(.chatGPT) }
    @objc private func launchChatGPT() { commitGreeting(); window?.orderOut(nil); AppLauncher.launchAndPlay(.chatGPT) }
    @objc private func previewHello() { preview(.hello) }
    @objc private func launchGemini() { commitGreeting(); window?.orderOut(nil); AppLauncher.launchAndPlay(.gemini) }
    @objc private func launchAntigravity() { commitGreeting(); window?.orderOut(nil); AppLauncher.launchAndPlay(.antigravity) }

    @objc private func selectStyle() { FXSettings.shared.classic = styleSwitch.selectedSegment == 1 }
    @objc private func toggleAutoTrigger() { FXSettings.shared.autoTrigger = (autoTriggerSwitch.state == .on) }
    @objc private func toggleHello() { FXSettings.shared.showHelloCalligraphy = (helloSwitch.state == .on) }
    @objc private func toggleUnhide() { FXSettings.shared.triggerOnUnhide = (unhideSwitch.state == .on) }
    @objc private func toggleFocusDim() { FXSettings.shared.focusDim = (focusDimSwitch.state == .on) }
    @objc private func toggleLogin() { FXSettings.shared.launchAtLogin = (loginSwitch.state == .on) }
    @objc private func toggleBootHello() { FXSettings.shared.helloOnLogin = (bootHelloSwitch.state == .on) }
}
