import AppKit
import MetalKit
import QuartzCore

/// Manages a borderless, 100% transparent, click-through Metal desktop overlay window.
/// Renders Gemini / Antigravity icon FX + live Apple-style cursive "hello, Dede" at up to 120fps.
@MainActor
final class FXOverlayController {
    static let shared = FXOverlayController()

    private var window: NSWindow?
    private var renderer: FXViewRenderer?
    private var mtkView: MTKView?
    private var completionHandler: (() -> Void)?

    func play(mode: FXMode, onComplete: (() -> Void)? = nil) {
        dismissImmediately()

        let screen = activeScreen()
        let frame = screen.frame

        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: frame.size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        win.setFrameOrigin(frame.origin)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)) + 25)
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        win.isReleasedWhenClosed = false

        let container = NSView(frame: NSRect(origin: .zero, size: frame.size))
        container.wantsLayer = true
        container.layer?.backgroundColor = CGColor.clear

        let metalView = MTKView(frame: container.bounds, device: FXMetalResources.shared.device)
        metalView.autoresizingMask = [.width, .height]
        metalView.colorPixelFormat = .bgra8Unorm
        metalView.clearColor = MTLClearColorMake(0, 0, 0, 0)
        metalView.framebufferOnly = true
        metalView.preferredFramesPerSecond = min(120, max(60, screen.maximumFramesPerSecond))
        metalView.wantsLayer = true
        if let metalLayer = metalView.layer as? CAMetalLayer {
            metalLayer.isOpaque = false
            metalLayer.backgroundColor = CGColor.clear
            metalLayer.contentsScale = screen.backingScaleFactor
        }

        let withHello = (mode == .hello) || FXSettings.shared.showHelloCalligraphy
        let dimStrength: Float = FXSettings.shared.focusDim ? 0.28 : 0.0
        let fxRenderer = FXViewRenderer(mode: mode, withHello: withHello, dimStrength: dimStrength) { [weak self, weak win] in
            guard let self, let win, self.window === win else { return }
            self.finishPlayback()
        }
        metalView.delegate = fxRenderer
        container.addSubview(metalView)

        win.contentView = container
        win.orderFrontRegardless()

        self.window = win
        self.mtkView = metalView
        self.renderer = fxRenderer
        self.completionHandler = onComplete
    }

    private func finishPlayback() {
        let cb = completionHandler
        dismissImmediately()
        cb?()
    }

    func dismissImmediately() {
        mtkView?.isPaused = true
        mtkView?.delegate = nil
        window?.orderOut(nil)
        window?.close()
        window = nil
        mtkView = nil
        renderer = nil
        completionHandler = nil
    }

    private func activeScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        for s in NSScreen.screens where NSMouseInRect(mouse, s.frame, false) {
            return s
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }
}
