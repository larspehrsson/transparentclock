import AppKit
import Combine

/// App-wide settings. Per-clock settings (time zone, format, size, color, position…) live in
/// `ClockConfig`, managed by `ClockManager`.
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

    @Published var showInMenuBar: Bool {
        didSet { UserDefaults.standard.set(showInMenuBar, forKey: "showInMenuBar") }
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
    /// Standard titled windows (for screen-sharing pickers) instead of borderless overlays.
    @Published var shareFriendlyWindow: Bool {
        didSet { UserDefaults.standard.set(shareFriendlyWindow, forKey: "shareFriendlyWindow") }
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

    private init() {
        self.showInMenuBar = UserDefaults.standard.bool(forKey: "showInMenuBar")
        self.pauseOnGlobalClickEnabled = UserDefaults.standard.bool(forKey: "pauseOnGlobalClickEnabled")
        self.shareFriendlyWindow = UserDefaults.standard.bool(forKey: "shareFriendlyWindow")
        self.ntpHourlyCheckEnabled = UserDefaults.standard.bool(forKey: "ntpHourlyCheckEnabled")
        let savedPauseDuration = UserDefaults.standard.object(forKey: "pauseOnGlobalClickDuration") as? Double
        self.pauseOnGlobalClickDuration = SettingsManager.clampPauseDuration(savedPauseDuration ?? 0.25)
        self.ntpServerHost = UserDefaults.standard.string(forKey: "ntpServerHost") ?? "time.apple.com"
        self.ntpServers = UserDefaults.standard.stringArray(forKey: "ntpServers") ?? ["time.apple.com", "pool.ntp.org"]
        let savedThreshold = UserDefaults.standard.object(forKey: "ntpThresholdSeconds") as? Double
        self.ntpThresholdSeconds = SettingsManager.clampThreshold(savedThreshold ?? 0.5)
    }
}

/// Wires app-wide settings to the clocks, the menu bar item, click-pause and time sync.
final class AppController {
    static let shared = AppController()

    private let settings = SettingsManager.shared
    private let menuBar = MenuBarController()
    private var cancellables: Set<AnyCancellable> = []

    func start() {
        let timeSync = TimeSyncManager.shared
        timeSync.hourlyCheckEnabled = settings.ntpHourlyCheckEnabled
        timeSync.serverHost = settings.ntpServerHost
        timeSync.thresholdSeconds = settings.ntpThresholdSeconds
        timeSync.checkNow(alwaysNotify: false)

        let clickPause = ClickPauseManager.shared
        clickPause.setPauseDuration(settings.pauseOnGlobalClickDuration)
        clickPause.setEnabled(settings.pauseOnGlobalClickEnabled)

        ClockManager.shared.showWindows()
        applyRunMode()
        NSApp.presentationOptions = NSApp.presentationOptions.subtracting([.autoHideMenuBar])

        // @Published publishes before the value is stored, so use the emitted value
        // (or hop to the next run loop turn) rather than reading the property.
        settings.$showInMenuBar.dropFirst().removeDuplicates()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.applyRunMode() } }
            .store(in: &cancellables)
        settings.$shareFriendlyWindow.dropFirst().removeDuplicates()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.applyRunMode() } }
            .store(in: &cancellables)
        settings.$pauseOnGlobalClickEnabled.dropFirst()
            .sink { ClickPauseManager.shared.setEnabled($0) }
            .store(in: &cancellables)
        settings.$pauseOnGlobalClickDuration.dropFirst()
            .sink { ClickPauseManager.shared.setPauseDuration($0) }
            .store(in: &cancellables)
        settings.$ntpHourlyCheckEnabled.dropFirst()
            .sink { TimeSyncManager.shared.hourlyCheckEnabled = $0 }
            .store(in: &cancellables)
        settings.$ntpServerHost.dropFirst()
            .sink { TimeSyncManager.shared.serverHost = $0 }
            .store(in: &cancellables)
        settings.$ntpThresholdSeconds.dropFirst()
            .sink { TimeSyncManager.shared.thresholdSeconds = $0 }
            .store(in: &cancellables)
    }

    /// Applies window style and Dock/menu bar mode. The standard (screen sharing) window
    /// forces a regular Dock app so meeting apps can list it.
    func applyRunMode() {
        let wantsAccessory = settings.shareFriendlyWindow ? false : settings.showInMenuBar
        let clocks = ClockManager.shared
        clocks.applyStyleToAll()

        let desiredPolicy: NSApplication.ActivationPolicy = wantsAccessory ? .accessory : .regular
        if NSApp.activationPolicy() != desiredPolicy {
            NSApp.setActivationPolicy(desiredPolicy)
        }
        if wantsAccessory {
            menuBar.start()
        } else {
            menuBar.stop()
            NSApp.activate(ignoringOtherApps: true)
        }
        clocks.orderFrontAll()

        // The default View menu only makes sense for the standard window
        if let viewItem = NSApp.mainMenu?.item(withTitle: "View") {
            viewItem.isHidden = !settings.shareFriendlyWindow
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsManager.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create the updater at launch so Sparkle's scheduled background checks run.
        _ = AppUpdater.shared
        AppController.shared.start()
        // With Settings as its only scene, SwiftUI opens the Settings window at launch; the
        // clocks are the app's windows, so close it (it opens normally from the menus).
        DispatchQueue.main.async {
            NSApp.windows
                .filter { $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" }
                .forEach { $0.close() }
        }
    }

    /// Clicking the Dock icon brings the clocks back (e.g. after closing the last one).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let manager = ClockManager.shared
        // If every clock is disabled, bring back the active one rather than showing nothing.
        if !manager.clocks.contains(where: { $0.config.isEnabled }) {
            manager.activeClock.config.isEnabled = true
        }
        manager.orderFrontAll()
        return true
    }

    /// The app lives in its clock windows; closing them shouldn't quit it.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Provides a custom Dock menu mirroring key actions from the app.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()

        let isDockMode = (NSApp.activationPolicy() == .regular)
        menu.addItem(ActionMenuItem(isDockMode ? "Show in Menu Bar (hide Dock)" : "Show in Dock") { [settings] in
            settings.showInMenuBar.toggle()
        })
        menu.addItem(.separator())

        ClockMenus.clockListItems().forEach(menu.addItem)
        menu.addItem(.separator())

        let pauseMs = Int(round(settings.pauseOnGlobalClickDuration * 1000))
        menu.addItem(ActionMenuItem("Pause \(pauseMs) ms on click", checked: settings.pauseOnGlobalClickEnabled) { [settings] in
            settings.pauseOnGlobalClickEnabled.toggle()
        })
        menu.addItem(.separator())

        menu.addItem(ActionMenuItem("Check for Updates…", enabled: AppUpdater.shared.canCheckForUpdates) {
            AppUpdater.shared.checkForUpdates()
        })
        menu.addItem(ActionMenuItem("Quit TransparentClock", key: "q") { NSApp.terminate(nil) })
        return menu
    }
}
