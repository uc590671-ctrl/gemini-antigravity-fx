import AppKit

/// Sleek frosted-glass macOS desktop preview & configuration panel accessible from the menu bar.
@MainActor
final class FXControlPanelController: NSWindowController {
    static let shared = FXControlPanelController()

    private var autoTriggerSwitch: NSSwitch!
    private var helloSwitch: NSSwitch!
    private var unhideSwitch: NSSwitch!
    private var focusDimSwitch: NSSwitch!
    private var loginSwitch: NSSwitch!
    private var bootHelloSwitch: NSSwitch!
    private var statusDot: NSView!
    private var statusLabel: NSTextField!

    private init() {
        let width: CGFloat = 580
        let height: CGFloat = 595
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "Gemini & Antigravity 启动特效 · hello, Dede"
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
        let titleLabel = makeLabel("Gemini & Antigravity 桌面启动特效", size: 18, weight: .semibold, color: .white)
        titleLabel.frame = NSRect(x: 24, y: height - 50, width: width - 48, height: 26)
        root.addSubview(titleLabel)

        let pill = NSView(frame: NSRect(x: 24, y: height - 78, width: 350, height: 22))
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 11
        pill.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        root.addSubview(pill)

        statusDot = NSView(frame: NSRect(x: 9, y: 7, width: 8, height: 8))
        statusDot.wantsLayer = true
        statusDot.layer?.cornerRadius = 4
        pill.addSubview(statusDot)

        statusLabel = makeLabel("", size: 11.5, weight: .medium, color: NSColor.white.withAlphaComponent(0.86))
        statusLabel.frame = NSRect(x: 23, y: 3, width: 320, height: 16)
        pill.addSubview(statusLabel)

        // Two App Effect Cards
        let cardW: CGFloat = (width - 24 * 2 - 14) / 2
        let cardH: CGFloat = 182
        let cardY: CGFloat = height - 78 - 14 - cardH

        root.addSubview(makeAppCard(
            frame: NSRect(x: 24, y: cardY, width: cardW, height: cardH),
            iconName: "gemini_color.png",
            title: "Gemini",
            desc: "四色星芒汇聚 + 手写 hello, Dede",
            accent: NSColor(calibratedRed: 0.25, green: 0.56, blue: 1.0, alpha: 1.0),
            previewAction: #selector(previewGemini),
            launchAction: #selector(launchGemini)
        ))

        root.addSubview(makeAppCard(
            frame: NSRect(x: 24 + cardW + 14, y: cardY, width: cardW, height: cardH),
            iconName: "antigravity_color.png",
            title: "Antigravity",
            desc: "反重力升空 + 手写 hello, Dede",
            accent: NSColor(calibratedRed: 0.98, green: 0.45, blue: 0.24, alpha: 1.0),
            previewAction: #selector(previewAntigravity),
            launchAction: #selector(launchAntigravity)
        ))

        // Apple-style Standalone "hello, Dede" Showcase Banner Card
        let helloBannerH: CGFloat = 56
        let helloBannerY: CGFloat = cardY - 12 - helloBannerH
        let banner = NSView(frame: NSRect(x: 24, y: helloBannerY, width: width - 48, height: helloBannerH))
        banner.wantsLayer = true
        banner.layer?.cornerRadius = 14
        banner.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.07).cgColor
        banner.layer?.borderWidth = 1
        banner.layer?.borderColor = NSColor(calibratedRed: 0.35, green: 0.78, blue: 0.65, alpha: 0.35).cgColor
        root.addSubview(banner)

        let hTitle = makeLabel("Apple 风格手写「hello, Dede」全屏展示", size: 13.5, weight: .semibold, color: .white)
        hTitle.frame = NSRect(x: 16, y: 28, width: 320, height: 19)
        banner.addSubview(hTitle)

        let hSub = makeLabel("流光四色连笔手写 + 星芒笔尖粒子，致敬经典 Mac 开机动画", size: 11, weight: .regular, color: NSColor.white.withAlphaComponent(0.62))
        hSub.frame = NSRect(x: 16, y: 10, width: 340, height: 15)
        banner.addSubview(hSub)

        let hBtn = NSButton(title: "✍️ 预览 hello, Dede", target: self, action: #selector(previewHello))
        hBtn.bezelStyle = .rounded
        hBtn.contentTintColor = NSColor(calibratedRed: 0.20, green: 0.80, blue: 0.54, alpha: 1.0)
        hBtn.frame = NSRect(x: banner.frame.width - 156, y: 14, width: 142, height: 28)
        banner.addSubview(hBtn)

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
            ("打开 Gemini / Antigravity 自动触发特效", "从程序坞、聚焦搜索或启动台打开时即刻播放", #selector(toggleAutoTrigger), { self.autoTriggerSwitch = $0 }),
            ("同步手写 Apple 风格「hello, Dede」", "图标绽放后在下方实时连笔书写你的专属问候", #selector(toggleHello), { self.helloSwitch = $0 }),
            ("从后台重新切回前台时也触发", "适合常驻后台不退出的窗口（冷却 15 秒）", #selector(toggleUnhide), { self.unhideSwitch = $0 }),
            ("柔光微暗背景聚焦", "关闭 = 纯净全透明桌面浮层（推荐）", #selector(toggleFocusDim), { self.focusDimSwitch = $0 }),
            ("Mac 开机自动在菜单栏静默驻留", "重启电脑后自动就绪，不占用桌面空间", #selector(toggleLogin), { self.loginSwitch = $0 }),
            ("Mac 开机登录时顺便写一次「hello, Dede」", "开启后每次登录桌面都会播放经典手写问候", #selector(toggleBootHello), { self.bootHelloSwitch = $0 })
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

            let tLbl = makeLabel(row.0, size: 12.2, weight: .medium, color: .white)
            tLbl.frame = NSRect(x: 16, y: y + rowH * 0.48, width: 410, height: 16)
            settingsBox.addSubview(tLbl)

            let sLbl = makeLabel(row.1, size: 10.2, weight: .regular, color: NSColor.white.withAlphaComponent(0.55))
            sLbl.frame = NSRect(x: 16, y: y + rowH * 0.12, width: 410, height: 14)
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
        iconName: String,
        title: String,
        desc: String,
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

        let glow = NSView(frame: NSRect(x: (frame.width - 72) * 0.5, y: frame.height - 84, width: 72, height: 72))
        glow.wantsLayer = true
        glow.layer?.cornerRadius = 36
        glow.layer?.backgroundColor = accent.withAlphaComponent(0.14).cgColor
        card.addSubview(glow)

        let imgView = NSImageView(frame: NSRect(x: (frame.width - 62) * 0.5, y: frame.height - 79, width: 62, height: 62))
        imgView.imageScaling = .scaleProportionallyUpOrDown
        imgView.image = NSImage(contentsOf: FXMetalResources.locateAsset(iconName))
        card.addSubview(imgView)

        let nameLbl = makeLabel(title, size: 15, weight: .semibold, color: .white)
        nameLbl.alignment = .center
        nameLbl.frame = NSRect(x: 12, y: frame.height - 104, width: frame.width - 24, height: 20)
        card.addSubview(nameLbl)

        let descLbl = makeLabel(desc, size: 11, weight: .regular, color: NSColor.white.withAlphaComponent(0.65))
        descLbl.alignment = .center
        descLbl.frame = NSRect(x: 10, y: frame.height - 123, width: frame.width - 20, height: 15)
        card.addSubview(descLbl)

        let prevBtn = NSButton(title: "✨ 预览桌面特效", target: self, action: previewAction)
        prevBtn.bezelStyle = .rounded
        prevBtn.contentTintColor = accent
        prevBtn.frame = NSRect(x: 16, y: 34, width: frame.width - 32, height: 26)
        card.addSubview(prevBtn)

        let launchBtn = NSButton(title: "打开 \(title) 并触发", target: self, action: launchAction)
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
        autoTriggerSwitch.state = s.autoTrigger ? .on : .off
        helloSwitch.state = s.showHelloCalligraphy ? .on : .off
        unhideSwitch.state = s.triggerOnUnhide ? .on : .off
        focusDimSwitch.state = s.focusDim ? .on : .off
        loginSwitch.state = s.launchAtLogin ? .on : .off
        bootHelloSwitch.state = s.helloOnLogin ? .on : .off

        if s.autoTrigger {
            statusDot.layer?.backgroundColor = NSColor(calibratedRed: 0.22, green: 0.86, blue: 0.48, alpha: 1.0).cgColor
            statusLabel.stringValue = "实时监听中 · hello, Dede 已就绪"
        } else {
            statusDot.layer?.backgroundColor = NSColor(calibratedRed: 1.0, green: 0.65, blue: 0.2, alpha: 1.0).cgColor
            statusLabel.stringValue = "已暂停自动监听 · 仍可随时预览特效"
        }
    }

    private func preview(_ mode: FXMode) {
        window?.orderOut(nil)
        FXOverlayController.shared.play(mode: mode) { [weak self] in
            self?.window?.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func previewGemini() { preview(.gemini) }
    @objc private func previewAntigravity() { preview(.antigravity) }
    @objc private func previewHello() { preview(.hello) }
    @objc private func launchGemini() { window?.orderOut(nil); AppLauncher.launchAndPlay(.gemini) }
    @objc private func launchAntigravity() { window?.orderOut(nil); AppLauncher.launchAndPlay(.antigravity) }

    @objc private func toggleAutoTrigger() { FXSettings.shared.autoTrigger = (autoTriggerSwitch.state == .on) }
    @objc private func toggleHello() { FXSettings.shared.showHelloCalligraphy = (helloSwitch.state == .on) }
    @objc private func toggleUnhide() { FXSettings.shared.triggerOnUnhide = (unhideSwitch.state == .on) }
    @objc private func toggleFocusDim() { FXSettings.shared.focusDim = (focusDimSwitch.state == .on) }
    @objc private func toggleLogin() { FXSettings.shared.launchAtLogin = (loginSwitch.state == .on) }
    @objc private func toggleBootHello() { FXSettings.shared.helloOnLogin = (bootHelloSwitch.state == .on) }
}
