import Foundation

@MainActor
final class FXSettings {
    static let shared = FXSettings()

    private let defaults = UserDefaults.standard
    private let kAutoTrigger = "fx.autoTrigger"
    private let kTriggerOnUnhide = "fx.triggerOnUnhide"
    private let kFocusDim = "fx.focusDim"
    private let kShowHelloCalligraphy = "fx.showHelloCalligraphy"
    private let kHelloOnLogin = "fx.helloOnLogin"

    static let launchAgentLabel = "com.dede.gemini-antigravity-fx"
    static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents")
            .appendingPathComponent("\(launchAgentLabel).plist")
    }

    private init() {
        defaults.register(defaults: [
            kAutoTrigger: true,
            kTriggerOnUnhide: false,
            kFocusDim: false,
            kShowHelloCalligraphy: true, // Apple-style cursive "hello, Dede" ON by default!
            kHelloOnLogin: false
        ])
    }

    var greeting: String {
        get { GreetingText.normalized(defaults.string(forKey: "fx.greeting") ?? "") }
        set {
            let text = GreetingText.normalized(newValue)
            guard text != greeting else { return }
            if text == GreetingText.original { defaults.removeObject(forKey: "fx.greeting") }
            else { defaults.set(text, forKey: "fx.greeting") }
            notifyChanged()
        }
    }

    var classic: Bool {
        get { defaults.bool(forKey: "fx.classic") }
        set { defaults.set(newValue, forKey: "fx.classic"); notifyChanged() }
    }

    var autoTrigger: Bool {
        get { defaults.bool(forKey: kAutoTrigger) }
        set { defaults.set(newValue, forKey: kAutoTrigger); notifyChanged() }
    }

    var triggerOnUnhide: Bool {
        get { defaults.bool(forKey: kTriggerOnUnhide) }
        set { defaults.set(newValue, forKey: kTriggerOnUnhide); notifyChanged() }
    }

    var focusDim: Bool {
        get { defaults.bool(forKey: kFocusDim) }
        set { defaults.set(newValue, forKey: kFocusDim); notifyChanged() }
    }

    var showHelloCalligraphy: Bool {
        get { defaults.bool(forKey: kShowHelloCalligraphy) }
        set { defaults.set(newValue, forKey: kShowHelloCalligraphy); notifyChanged() }
    }

    var helloOnLogin: Bool {
        get { defaults.bool(forKey: kHelloOnLogin) }
        set {
            defaults.set(newValue, forKey: kHelloOnLogin)
            if launchAtLogin { setLaunchAtLogin(enabled: true) }
            notifyChanged()
        }
    }

    var launchAtLogin: Bool {
        get { FileManager.default.fileExists(atPath: Self.launchAgentURL.path) }
        set { setLaunchAtLogin(enabled: newValue); notifyChanged() }
    }

    private func setLaunchAtLogin(enabled: Bool) {
        let fm = FileManager.default
        let url = Self.launchAgentURL
        if enabled {
            let dir = url.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let execPath = Bundle.main.executablePath ?? CommandLine.arguments[0]
            var progArgs = [execPath, "--silent"]
            if helloOnLogin { progArgs.append("--boot-hello") }
            let plist: [String: Any] = [
                "Label": Self.launchAgentLabel,
                "ProgramArguments": progArgs,
                "RunAtLoad": true,
                "KeepAlive": false,
                "ProcessType": "Interactive"
            ]
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: url)
            }
        } else {
            try? fm.removeItem(at: url)
        }
    }

    static let changedNotification = Notification.Name("FXSettingsChanged")
    private func notifyChanged() {
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }
}
