import AppKit

/// The menu bar item shown in menu bar mode. Its title shows the first enabled clock; its menu
/// has a submenu for every clock.
final class MenuBarController: NSObject, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var timer: Timer?
    private let settings = SettingsManager.shared

    /// Creates the status item and starts a timer to refresh the clock title.
    func start() {
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            let menu = NSMenu()
            menu.delegate = self
            statusItem?.menu = menu
        }
        updateTitle()

        // Common modes keep the title ticking while a menu is open.
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.updateTitle() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Removes the status item and stops the refresh timer.
    func stop() {
        timer?.invalidate()
        timer = nil
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
        }
        statusItem = nil
    }

    private func updateTitle() {
        let clocks = ClockManager.shared.clocks
        guard let first = clocks.first(where: { $0.config.isEnabled }) ?? clocks.first else { return }
        statusItem?.button?.title = " " + TimeFormatHelper.string(for: first.config)
    }

    /// Rebuilds the menu each time it opens so it reflects current settings.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(ActionMenuItem("Show in Dock") { [settings] in settings.showInMenuBar = false })
        menu.addItem(.separator())

        ClockMenus.clockListItems().forEach(menu.addItem)
        menu.addItem(.separator())

        let pauseMs = Int(round(settings.pauseOnGlobalClickDuration * 1000))
        menu.addItem(ActionMenuItem("Pause \(pauseMs) ms on click", checked: settings.pauseOnGlobalClickEnabled) { [settings] in
            settings.pauseOnGlobalClickEnabled.toggle()
        })
        menu.addItem(ActionMenuItem("Settings…") { ClockMenus.openSettings() })
        menu.addItem(ActionMenuItem("Check for Updates…") { AppUpdater.shared.checkForUpdates() })
        menu.addItem(ActionMenuItem("Quit TransparentClock", key: "q") { NSApp.terminate(nil) })

        if let ts = UserDefaults.standard.object(forKey: "lastTimeCheckTimestamp") as? Double {
            let df = DateFormatter()
            df.dateStyle = .short
            df.timeStyle = .medium
            menu.addItem(.separator())
            menu.addItem(ClockMenus.disabled("Last time check: \(df.string(from: Date(timeIntervalSince1970: ts)))"))
        }
    }
}
