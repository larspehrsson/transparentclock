import AppKit
import SwiftUI

final class MenuBarController: ObservableObject {
    private var statusItem: NSStatusItem?
    private var timer: Timer?
    private let settings = SettingsManager.shared

    /// Creates or updates the status item and starts a timer to refresh the clock title.
    /// Sets up an attached menu and ensures updates occur in common and event-tracking run loop modes.
    func start() {
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        }
        // Set a template icon so it's visible in the menu bar
        
        updateTitle()
        statusItem?.button?.appearsDisabled = false
        statusItem?.menu = buildMenu()

        // Update the clock text periodically. Add timer to common modes so it updates
        // while the app is in event tracking (e.g., interacting with the menu bar).
        timer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateTitle()
        }
        RunLoop.main.add(t, forMode: .common)
        RunLoop.main.add(t, forMode: .eventTracking)
        timer = t
    }

    /// Removes the status item and stops the refresh timer.
    func stop() {
        timer?.invalidate(); timer = nil
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
        }
        statusItem = nil
    }

    /// Updates the status item title with the current time and reattaches the menu.
    private func updateTitle() {
        let formatter = DateFormatter()
        // Honor selected time zone and format preferences
        let tzId = settings.timeZoneIdentifier
        let use12 = settings.use12HourClock
        let frac = max(0, min(2, settings.fractionDigits))
        var fmt = use12 ? "h:mm:ss" : "HH:mm:ss"
        if frac > 0 { fmt += "." + String(repeating: "S", count: frac) }
        if use12 { fmt += " a" }
        formatter.dateFormat = fmt
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if tzId == "system" {
            formatter.timeZone = .current
        } else {
            formatter.timeZone = TimeZone(identifier: tzId) ?? .current
        }
        let title = formatter.string(from: Date())
        statusItem?.button?.title = " " + title // leading space so icon and text don't touch
        // Keep the menu attached
        statusItem?.menu = buildMenu()
    }

    /// Builds the menu attached to the status item, reflecting current settings.
    /// - Returns: A fully configured `NSMenu`.
    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let alwaysOnTop = settings.isAlwaysOnTop
        let isDockMode = (NSApp.activationPolicy() == .regular)
        let fontSize = settings.fontSize
        let pauseOnClick = settings.pauseOnGlobalClickEnabled

        let toggleMode = NSMenuItem(title: isDockMode ? "Show in Menu Bar (hide Dock)" : "Show in Dock",
                                    action: #selector(toggleRunMode), keyEquivalent: "")
        toggleMode.target = self
        menu.addItem(toggleMode)

        menu.addItem(NSMenuItem.separator())

        let alwaysItem = NSMenuItem(title: "Always on top", action: #selector(toggleAlwaysOnTop), keyEquivalent: "")
        alwaysItem.state = alwaysOnTop ? .on : .off
        alwaysItem.target = self
        menu.addItem(alwaysItem)

        let pauseMs = Int(round(settings.pauseOnGlobalClickDuration * 1000))
        let pauseItem = NSMenuItem(title: "Pause \(pauseMs) ms on click", action: #selector(togglePauseOnClick), keyEquivalent: "")
        pauseItem.state = pauseOnClick ? .on : .off
        pauseItem.target = self
        menu.addItem(pauseItem)

        let inc = NSMenuItem(title: "Increase Size", action: #selector(increaseSize), keyEquivalent: "")
        inc.target = self
        let dec = NSMenuItem(title: "Decrease Size", action: #selector(decreaseSize), keyEquivalent: "")
        dec.target = self
        let reset = NSMenuItem(title: "Reset Size", action: #selector(resetSize), keyEquivalent: "")
        reset.target = self
        let centerItem = NSMenuItem(title: "Center Window", action: #selector(centerWindow), keyEquivalent: "")
        centerItem.target = self
        let copy = NSMenuItem(title: "Copy Current Time", action: #selector(copyCurrentTime), keyEquivalent: "")
        copy.target = self
        menu.addItem(copy)
        menu.addItem(inc)
        menu.addItem(dec)
        menu.addItem(reset)
        menu.addItem(centerItem)

        menu.addItem(NSMenuItem.separator())

        // Time Zone submenu
        let tzMenu = NSMenu(title: "Time Zone")
        let tzHeader = NSMenuItem(title: "Use System Time Zone", action: #selector(setTimeZoneFromMenu(_:)), keyEquivalent: "")
        tzHeader.target = self
        tzHeader.representedObject = "system"
        let currentTzId = settings.timeZoneIdentifier
        tzHeader.state = (currentTzId == "system") ? .on : .off
        tzMenu.addItem(tzHeader)

        tzMenu.addItem(NSMenuItem.separator())
        // Quick presets
        let quick: [(String, String)] = [
            ("UTC (GMT)", "UTC"),
            ("US/Pacific", "America/Los_Angeles"),
            ("US/Eastern", "America/New_York"),
            ("Europe/London", "Europe/London"),
            ("Europe/Paris", "Europe/Paris"),
            ("Asia/Tokyo", "Asia/Tokyo"),
            ("Australia/Sydney", "Australia/Sydney")
        ]
        for (name, id) in quick {
            let item = NSMenuItem(title: name, action: #selector(setTimeZoneFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.state = (currentTzId == id) ? .on : .off
            tzMenu.addItem(item)
        }
        tzMenu.addItem(NSMenuItem.separator())
        // One representative city per unique GMT offset
        let offsetSub = NSMenu(title: "By GMT Offset")
        for (name, id) in Self.makeOffsetOptions() {
            let item = NSMenuItem(title: name, action: #selector(setTimeZoneFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.state = (currentTzId == id) ? .on : .off
            offsetSub.addItem(item)
        }
        let offsetRoot = NSMenuItem(title: "By GMT Offset", action: nil, keyEquivalent: "")
        offsetRoot.submenu = offsetSub
        tzMenu.addItem(offsetRoot)
        let currentName: String = {
            if currentTzId == "system" { return "System (\(TimeZone.current.identifier))" }
            return TimeZone(identifier: currentTzId)?.identifier ?? currentTzId
        }()
        let hintTz = NSMenuItem()
        hintTz.isEnabled = false
        hintTz.title = "Current: \(currentName)"
        tzMenu.addItem(hintTz)

        let tzRoot = NSMenuItem()
        tzRoot.title = "Time Zone"
        tzRoot.submenu = tzMenu
        menu.addItem(tzRoot)

        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)

        let quit = NSMenuItem(title: "Quit TransparentClock", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        // Small hint for current size
        let hint = NSMenuItem()
        hint.isEnabled = false
        hint.title = String(format: "Size: %.0f pt", fontSize == 0 ? 60.0 : fontSize)
        menu.addItem(hint)

        // Last time check timestamp
        if let ts = UserDefaults.standard.object(forKey: "lastTimeCheckTimestamp") as? Double {
            let date = Date(timeIntervalSince1970: ts)
            let df = DateFormatter()
            df.dateStyle = .short
            df.timeStyle = .medium
            // Honor selected time zone
            let tzId = settings.timeZoneIdentifier
            if tzId == "system" { df.timeZone = .current } else { df.timeZone = TimeZone(identifier: tzId) ?? .current }
            let last = NSMenuItem()
            last.isEnabled = false
            last.title = "Last time check: \(df.string(from: date))"
            menu.addItem(last)
        }

        return menu
    }

    /// Copies the current time to the clipboard using the configured format and time zone.
    @objc private func copyCurrentTime() {
        TimeFormatHelper.copyToClipboard(
            use12HourClock: settings.use12HourClock,
            fractionDigits: settings.fractionDigits,
            timeZoneIdentifier: settings.timeZoneIdentifier
        )
    }

    /// Sets the preferred time zone from a menu item and refreshes the status title/menu.
    @objc private func setTimeZoneFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, !id.isEmpty else { return }
        settings.timeZoneIdentifier = id
        updateTitle()
    }

    /// Produces one representative city per unique GMT offset, sorted by offset.
    private static func makeOffsetOptions() -> [(String, String)] {
        let date = Date()
        var byOffset: [Int: String] = [:]
        for id in TimeZone.knownTimeZoneIdentifiers {
            guard let tz = TimeZone(identifier: id) else { continue }
            let offset = tz.secondsFromGMT(for: date)
            if let existing = byOffset[offset] {
                if existing.hasPrefix("Etc/") && !id.hasPrefix("Etc/") {
                    byOffset[offset] = id
                }
            } else {
                byOffset[offset] = id
            }
        }
        func offsetLabel(_ seconds: Int) -> String {
            let sign = seconds >= 0 ? "+" : "-"
            let absSec = abs(seconds)
            let h = absSec / 3600
            let m = (absSec % 3600) / 60
            return String(format: "GMT%@%02d:%02d", sign, h, m)
        }
        return byOffset
            .map { (offset: $0.key, id: $0.value) }
            .sorted { $0.offset < $1.offset }
            .map { pair in
                let label = offsetLabel(pair.offset)
                return ("\(label) – \(pair.id)", pair.id)
            }
    }

    /// Toggles between Dock app and Menu Bar accessory modes and updates the UI immediately.
    @objc private func toggleRunMode() {
        settings.showInMenuBar.toggle()
        // Apply immediately for snappy UX; SwiftUI App will also sync via AppStorage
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
        // Refresh the status menu label immediately
        updateTitle()
    }

    /// Toggles the host window's level between normal and floating (always-on-top).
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

    /// Toggles the pause-on-global-click preference.
    @objc private func togglePauseOnClick() {
        settings.pauseOnGlobalClickEnabled.toggle()
        updateTitle()
    }

    /// Increases the clock font size and resizes the window accordingly.
    @objc private func increaseSize() {
        let newSize = min((settings.fontSize == 0 ? 60.0 : settings.fontSize) + 2.0, 400.0)
        settings.fontSize = newSize
        if !settings.shareFriendlyWindow {
            if let window = NSApplication.shared.windows.first {
                let size = TransparentClockApp.desiredWindowSize(for: newSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                TransparentClockApp.setContentSizePreservingOrigin(window, size)
            }
        }
    }

    /// Decreases the clock font size and resizes the window accordingly.
    @objc private func decreaseSize() {
        let newSize = max((settings.fontSize == 0 ? 60.0 : settings.fontSize) - 2.0, 12.0)
        settings.fontSize = newSize
        if !settings.shareFriendlyWindow {
            if let window = NSApplication.shared.windows.first {
                let size = TransparentClockApp.desiredWindowSize(for: newSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                TransparentClockApp.setContentSizePreservingOrigin(window, size)
            }
        }
    }

    /// Resets the clock font size to the default and resizes the window.
    @objc private func resetSize() {
        let newSize = 60.0
        settings.fontSize = newSize
        if !settings.shareFriendlyWindow {
            if let window = NSApplication.shared.windows.first {
                let size = TransparentClockApp.desiredWindowSize(for: newSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                TransparentClockApp.setContentSizePreservingOrigin(window, size)
            }
        }
    }

    @objc private func checkForUpdates() {
        AppUpdater.shared.checkForUpdates()
    }

    /// Quits the application.
    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    /// Centers the clock window on the active screen and resets saved origin.
    @objc private func centerWindow() {
        guard let window = NSApplication.shared.windows.first else { return }
        // Determine target screen: use the screen the window is currently on, else main
        let targetScreen = window.screen ?? NSScreen.main
        if let screen = targetScreen {
            let screenFrame = screen.visibleFrame
            var newFrame = window.frame
            newFrame.origin.x = screenFrame.midX - newFrame.size.width / 2.0
            newFrame.origin.y = screenFrame.midY - newFrame.size.height / 2.0
            window.setFrame(newFrame, display: true, animate: true)
        } else {
            window.center()
        }
        // Also clear any persisted custom origin so future launches start centered logic-wise
        let settings = SettingsManager.shared
        settings.windowOriginSaved = false
        settings.windowOriginX = .nan
        settings.windowOriginY = .nan
    }
}
