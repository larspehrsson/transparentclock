import AppKit
import Combine

class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    private static func clampPauseDuration(_ value: Double) -> Double {
        guard value.isFinite else { return 0.25 }
        return max(0.0, min(2.0, value))
    }

    private static func clampThreshold(_ value: Double) -> Double {
        guard value.isFinite else { return 0.5 }
        return max(0.0, min(5.0, value))
    }

    @Published var use12HourClock: Bool {
        didSet { UserDefaults.standard.set(use12HourClock, forKey: "use12HourClock") }
    }
    @Published var fractionDigits: Int {
        didSet { UserDefaults.standard.set(fractionDigits, forKey: "fractionDigits") }
    }
    @Published var timeZoneIdentifier: String {
        didSet { UserDefaults.standard.set(timeZoneIdentifier, forKey: "timeZoneIdentifier") }
    }
    @Published var isAlwaysOnTop: Bool {
        didSet { UserDefaults.standard.set(isAlwaysOnTop, forKey: "isAlwaysOnTop") }
    }
    @Published var showInMenuBar: Bool {
        didSet { UserDefaults.standard.set(showInMenuBar, forKey: "showInMenuBar") }
    }
    @Published var fontSize: Double {
        didSet { UserDefaults.standard.set(fontSize, forKey: "fontSize") }
    }
    @Published var pauseOnGlobalClickEnabled: Bool {
        didSet { UserDefaults.standard.set(pauseOnGlobalClickEnabled, forKey: "pauseOnGlobalClickEnabled") }
    }
    @Published var pauseOnGlobalClickDuration: Double {
        didSet {
            let clamped = SettingsManager.clampPauseDuration(pauseOnGlobalClickDuration)
            if pauseOnGlobalClickDuration != clamped {
                pauseOnGlobalClickDuration = clamped
                return
            }
            UserDefaults.standard.set(pauseOnGlobalClickDuration, forKey: "pauseOnGlobalClickDuration")
        }
    }
    @Published var shareFriendlyWindow: Bool {
        didSet { UserDefaults.standard.set(shareFriendlyWindow, forKey: "shareFriendlyWindow") }
    }
    @Published var useNamedColor: Bool {
        didSet { UserDefaults.standard.set(useNamedColor, forKey: "useNamedColor") }
    }
    @Published var namedColorIndex: Int {
        didSet { UserDefaults.standard.set(namedColorIndex, forKey: "namedColorIndex") }
    }
    @Published var backgroundOpacity: Double {
        didSet { UserDefaults.standard.set(backgroundOpacity, forKey: "backgroundOpacity") }
    }
    @Published var ntpHourlyCheckEnabled: Bool {
        didSet { UserDefaults.standard.set(ntpHourlyCheckEnabled, forKey: "ntpHourlyCheckEnabled") }
    }
    @Published var ntpServerHost: String {
        didSet { UserDefaults.standard.set(ntpServerHost, forKey: "ntpServerHost") }
    }
    @Published var ntpServers: [String] {
        didSet { UserDefaults.standard.set(ntpServers, forKey: "ntpServers") }
    }
    @Published var ntpThresholdSeconds: Double {
        didSet {
            let clamped = SettingsManager.clampThreshold(ntpThresholdSeconds)
            if ntpThresholdSeconds != clamped {
                ntpThresholdSeconds = clamped
                return
            }
            UserDefaults.standard.set(ntpThresholdSeconds, forKey: "ntpThresholdSeconds")
        }
    }
    @Published var rotation: Double {
        didSet { UserDefaults.standard.set(rotation, forKey: "rotation") }
    }
    @Published var windowOriginSaved: Bool {
        didSet { UserDefaults.standard.set(windowOriginSaved, forKey: "windowOriginSaved") }
    }
    @Published var windowOriginX: Double {
        didSet { UserDefaults.standard.set(windowOriginX, forKey: "windowOriginX") }
    }
    @Published var windowOriginY: Double {
        didSet { UserDefaults.standard.set(windowOriginY, forKey: "windowOriginY") }
    }

    private init() {
        self.use12HourClock = UserDefaults.standard.bool(forKey: "use12HourClock")
        self.fractionDigits = UserDefaults.standard.integer(forKey: "fractionDigits")
        self.timeZoneIdentifier = UserDefaults.standard.string(forKey: "timeZoneIdentifier") ?? "system"
        self.isAlwaysOnTop = UserDefaults.standard.bool(forKey: "isAlwaysOnTop")
        self.showInMenuBar = UserDefaults.standard.bool(forKey: "showInMenuBar")
        self.fontSize = UserDefaults.standard.double(forKey: "fontSize")
        self.pauseOnGlobalClickEnabled = UserDefaults.standard.bool(forKey: "pauseOnGlobalClickEnabled")
        self.shareFriendlyWindow = UserDefaults.standard.bool(forKey: "shareFriendlyWindow")
        self.useNamedColor = UserDefaults.standard.bool(forKey: "useNamedColor")
        self.namedColorIndex = UserDefaults.standard.integer(forKey: "namedColorIndex")
        self.backgroundOpacity = UserDefaults.standard.double(forKey: "backgroundOpacity")
        self.ntpHourlyCheckEnabled = UserDefaults.standard.bool(forKey: "ntpHourlyCheckEnabled")
        let savedPauseDuration = UserDefaults.standard.object(forKey: "pauseOnGlobalClickDuration") as? Double
        self.pauseOnGlobalClickDuration = SettingsManager.clampPauseDuration(savedPauseDuration ?? 0.25)
        self.ntpServerHost = UserDefaults.standard.string(forKey: "ntpServerHost") ?? "time.apple.com"
        self.ntpServers = UserDefaults.standard.stringArray(forKey: "ntpServers") ?? ["time.apple.com", "pool.ntp.org"]
        let savedThreshold = UserDefaults.standard.object(forKey: "ntpThresholdSeconds") as? Double
        self.ntpThresholdSeconds = SettingsManager.clampThreshold(savedThreshold ?? 0.5)
        self.rotation = UserDefaults.standard.double(forKey: "rotation")
        self.windowOriginSaved = UserDefaults.standard.bool(forKey: "windowOriginSaved")
        self.windowOriginX = UserDefaults.standard.object(forKey: "windowOriginX") as? Double ?? .nan
        self.windowOriginY = UserDefaults.standard.object(forKey: "windowOriginY") as? Double ?? .nan
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsManager.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create the updater at launch so Sparkle's scheduled background checks run.
        _ = AppUpdater.shared
    }

    /// Provides a custom Dock menu mirroring key actions from the app.
    /// - Parameter sender: The application instance.
    /// - Returns: An `NSMenu` for the Dock tile.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()

        let isDockMode = (NSApp.activationPolicy() == .regular)
        let toggle = NSMenuItem(title: isDockMode ? "Show in Menu Bar (hide Dock)" : "Show in Dock",
                                action: #selector(toggleRunMode), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        menu.addItem(NSMenuItem.separator())

        let copy = NSMenuItem(title: "Copy Current Time", action: #selector(copyCurrentTime), keyEquivalent: "")
        copy.target = self
        menu.addItem(copy)

        let alwaysOnTop = settings.isAlwaysOnTop
        let alwaysItem = NSMenuItem(title: "Always on top", action: #selector(toggleAlwaysOnTop), keyEquivalent: "")
        alwaysItem.state = alwaysOnTop ? .on : .off
        alwaysItem.target = self
        menu.addItem(alwaysItem)

        let pauseOnClick = settings.pauseOnGlobalClickEnabled
        let pauseMs = Int(round(settings.pauseOnGlobalClickDuration * 1000))
        let pauseItem = NSMenuItem(title: "Pause \(pauseMs) ms on click", action: #selector(togglePauseOnClick), keyEquivalent: "")
        pauseItem.state = pauseOnClick ? .on : .off
        pauseItem.target = self
        menu.addItem(pauseItem)

        let rotateItem = NSMenuItem(title: "Rotate", action: #selector(rotate), keyEquivalent: "")
        rotateItem.target = self
        menu.addItem(rotateItem)

        menu.addItem(NSMenuItem.separator())

        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        updates.isEnabled = AppUpdater.shared.canCheckForUpdates
        menu.addItem(updates)

        let quit = NSMenuItem(title: "Quit TransparentClock", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        return menu
    }

    /// Toggles between Dock app and Menu Bar accessory activation policies.
    @objc private func toggleRunMode() {
        settings.showInMenuBar.toggle()
        DispatchQueue.main.async {
            let desiredPolicy: NSApplication.ActivationPolicy = self.settings.shareFriendlyWindow ? .regular : (self.settings.showInMenuBar ? .accessory : .regular)
            NSApp.setActivationPolicy(desiredPolicy)
            if let w = NSApplication.shared.windows.first {
                if desiredPolicy == .regular {
                    w.makeKeyAndOrderFront(nil)
                    NSApp.activate(ignoringOtherApps: true)
                } else {
                    w.orderFrontRegardless()
                }
            }
        }
    }

    /// Toggles the window's always-on-top state from the Dock menu.
    @objc private func toggleAlwaysOnTop() {
        settings.isAlwaysOnTop.toggle()
        if let window = NSApplication.shared.windows.first {
            if settings.shareFriendlyWindow {
                window.level = .normal
            } else {
                window.level = settings.isAlwaysOnTop ? .floating : .normal
            }
        }
    }

    /// Toggles the pause-on-global-click preference from the Dock menu.
    @objc private func togglePauseOnClick() {
        settings.pauseOnGlobalClickEnabled.toggle()
    }

    @objc private func rotate() {
        let rotations = [0.0, 90.0, 180.0, 270.0]
        let currentRotation = settings.rotation
        let currentIndex = rotations.firstIndex(of: currentRotation) ?? 0
        let nextIndex = (currentIndex + 1) % rotations.count
        settings.rotation = rotations[nextIndex]
    }

    /// Copies the current time to the clipboard using the configured format and time zone.
    @objc private func copyCurrentTime() {
        TimeFormatHelper.copyToClipboard(
            use12HourClock: settings.use12HourClock,
            fractionDigits: settings.fractionDigits,
            timeZoneIdentifier: settings.timeZoneIdentifier
        )
    }

    @objc private func checkForUpdates() {
        AppUpdater.shared.checkForUpdates()
    }

    /// Quits the application.
    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
