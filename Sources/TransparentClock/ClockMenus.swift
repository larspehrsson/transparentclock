import AppKit

/// A menu item that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, enabled: Bool = true, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        state = checked ? .on : .off
        isEnabled = enabled
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() { handler() }
}

/// AppKit menus shared by a clock's right-click menu, the menu bar item and the Dock menu.
enum ClockMenus {
    static let namedColors = [
        "Black", "White", "Gray", "Brown", "Red", "Orange", "Yellow", "Green",
        "Mint", "Teal", "Cyan", "Blue", "Indigo", "Purple", "Pink",
    ]

    /// A submenu item with the given title and items.
    static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        root.submenu = menu
        return root
    }

    static func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    /// Everything that can be set on one clock.
    static func settingsItems(for clock: Clock) -> [NSMenuItem] {
        let c = clock.config
        let manager = ClockManager.shared
        var items: [NSMenuItem] = []

        items.append(ActionMenuItem("Copy Current Time") { clock.copyCurrentTime() })
        items.append(.separator())

        items.append(timeZoneMenu(for: clock))
        items.append(timeZoneLabelMenu(for: clock))
        items.append(ActionMenuItem("Name…") { promptForName(clock) })
        items.append(ActionMenuItem("12-hour clock (am/pm)", checked: c.use12HourClock) { clock.config.use12HourClock.toggle() })
        items.append(submenu("Fractional Seconds", [(0, "None"), (1, ".1"), (2, ".2")].map { digits, title in
            ActionMenuItem(title, checked: c.fractionDigits == digits) { clock.config.fractionDigits = digits }
        }))
        items.append(.separator())

        var colorItems: [NSMenuItem] = namedColors.indices.map { idx in
            ActionMenuItem(namedColors[idx], checked: c.useNamedColor && c.namedColorIndex == idx) {
                clock.config.namedColorIndex = idx
                clock.config.useNamedColor = true
            }
        }
        colorItems.append(.separator())
        colorItems.append(ActionMenuItem("Use 64-Color Wheel", checked: !c.useNamedColor) { clock.config.useNamedColor = false })
        items.append(submenu("Color", colorItems))
        items.append(submenu("Size", [
            ActionMenuItem("Increase") { clock.increaseSize() },
            ActionMenuItem("Decrease") { clock.decreaseSize() },
            ActionMenuItem("Reset") { clock.resetSize() },
            disabled(String(format: "Size: %.0f pt", c.fontSize)),
        ]))
        items.append(submenu("Background Opacity", [
            ActionMenuItem("Increase") { clock.config.backgroundOpacity = min(clock.config.backgroundOpacity + 0.05, 1.0) },
            ActionMenuItem("Decrease") { clock.config.backgroundOpacity = max(clock.config.backgroundOpacity - 0.05, 0.0) },
            ActionMenuItem("Reset") { clock.config.backgroundOpacity = 0.25 },
        ]))
        items.append(submenu("Rotation", [0.0, 90.0, 180.0, 270.0].map { degrees in
            ActionMenuItem(degrees == 0 ? "None" : "\(Int(degrees))°", checked: c.rotation == degrees) { clock.config.rotation = degrees }
        }))
        items.append(ActionMenuItem("Always on Top", checked: c.isAlwaysOnTop, enabled: !SettingsManager.shared.shareFriendlyWindow) {
            clock.config.isAlwaysOnTop.toggle()
        })
        items.append(ActionMenuItem("Center Window") { manager.center(clock) })
        items.append(.separator())

        items.append(ActionMenuItem("Enabled", checked: c.isEnabled) { clock.config.isEnabled.toggle() })
        items.append(ActionMenuItem("New Clock") { manager.addClock(basedOn: clock) })
        items.append(ActionMenuItem("Delete This Clock", enabled: manager.canClose) { manager.close(clock) })
        return items
    }

    static func timeZoneMenu(for clock: Clock) -> NSMenuItem {
        let current = clock.config.timeZoneIdentifier
        func item(_ title: String, _ id: String) -> NSMenuItem {
            ActionMenuItem(title, checked: current == id) { clock.config.timeZoneIdentifier = id }
        }
        var items: [NSMenuItem] = [item(TimeZoneOptions.systemName(), "system"), .separator()]
        items += TimeZoneOptions.quick.map { item($0.name, $0.id) }
        items.append(.separator())
        items.append(submenu("By GMT Offset", TimeZoneOptions.byOffset().map { item($0.name, $0.id) }))
        items.append(disabled("Current: \(current == "system" ? TimeZoneOptions.systemName() : current)"))
        return submenu("Time Zone", items)
    }

    static func timeZoneLabelMenu(for clock: Clock) -> NSMenuItem {
        let items = TimeZoneLabelStyle.allCases.map { style -> NSMenuItem in
            var title = style.title
            if style != .none {
                var preview = clock.config
                preview.timeZoneLabelStyle = style
                if let example = TimeFormatHelper.zoneLabel(for: preview) { title += " (\(example))" }
            }
            return ActionMenuItem(title, checked: clock.config.timeZoneLabelStyle == style) {
                clock.config.timeZoneLabelStyle = style
                if style == .name && clock.config.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    promptForName(clock)
                }
            }
        }
        return submenu("Show Time Zone", items)
    }

    /// Asks for a clock's name (shown in menus, window titles and, optionally, after the time).
    static func promptForName(_ clock: Clock) {
        let alert = NSAlert()
        alert.messageText = "Clock Name"
        alert.informativeText = "Shown in menus and window titles, and after the time when Show Time Zone is set to Clock Name. Leave empty to use the city."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = clock.config.name
        field.placeholderString = TimeFormatHelper.cityName(for: clock.config.timeZone)
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            clock.config.name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// One submenu per clock (titled with its name and current time), plus "New Clock".
    static func clockListItems() -> [NSMenuItem] {
        let manager = ClockManager.shared
        var items: [NSMenuItem] = manager.clocks.map { clock in
            let state = clock.config.isEnabled ? TimeFormatHelper.string(for: clock.config) : "disabled"
            let item = submenu("\(clock.config.displayName) — \(state)", settingsItems(for: clock))
            item.state = clock.config.isEnabled ? .on : .off
            return item
        }
        items.append(ActionMenuItem("New Clock") { manager.addClock() })
        items.append(ActionMenuItem("Show Clocks") { manager.orderFrontAll() })
        return items
    }

    static func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if #available(macOS 13, *) {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        } else {
            NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
    }
}
