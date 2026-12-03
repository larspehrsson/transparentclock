import SwiftUI
import AppKit

@main
struct TransparentClockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var clocks = ClockManager.shared
    @StateObject private var timeSync = TimeSyncManager.shared

    // Clock windows are AppKit windows owned by ClockManager (one per clock), created in
    // AppDelegate.applicationDidFinishLaunching; this scene only provides Settings and menus.
    var body: some Scene {
        Settings {
            // Every pane shares one fixed size so the window doesn't jump when switching tabs.
            TabView {
                ClocksSettingsView(manager: clocks)
                    .settingsPane()
                    .tabItem {
                        Label("Clocks", systemImage: "clock")
                    }
                GeneralSettingsView(settings: settings)
                    .settingsPane()
                    .tabItem {
                        Label("General", systemImage: "gearshape")
                    }
                TimeSyncSettingsView(settings: settings)
                    .settingsPane()
                    .tabItem {
                        Label("Alerts", systemImage: "bell")
                    }
                ServerSettingsView(settings: settings)
                    .settingsPane()
                    .tabItem {
                        Label("Servers", systemImage: "network")
                    }
                UpdateSettingsView()
                    .settingsPane()
                    .tabItem {
                        Label("Updates", systemImage: "arrow.triangle.2.circlepath")
                    }
            }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Clock") { clocks.addClock() }
                    .keyboardShortcut("n", modifiers: [.command])
                Menu("New Clock in Time Zone") {
                    Button(TimeZoneOptions.systemName()) { clocks.addClock(timeZoneIdentifier: "system") }
                    Divider()
                    ForEach(TimeZoneOptions.quick, id: \.id) { opt in
                        Button(opt.name) { clocks.addClock(timeZoneIdentifier: opt.id) }
                    }
                }
                // Disabling keeps the clock's settings; deleting is separate and explicit.
                Button("Disable Clock") { clocks.activeClock.config.isEnabled = false }
                Button("Delete Clock") { clocks.close(clocks.activeClock) }
                    .disabled(!clocks.canClose)
                Button("Show All Clocks") { clocks.orderFrontAll() }
            }

            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton()
            }

            CommandMenu("Appearance") {
                Text("Clock: \(clocks.activeClock.config.displayName)")
                Divider()
                Menu("Size") {
                    Button("Increase") { clocks.activeClock.increaseSize() }
                        .keyboardShortcut("=", modifiers: [.command])
                    Button("Decrease") { clocks.activeClock.decreaseSize() }
                        .keyboardShortcut("-", modifiers: [.command])
                    Button("Reset") { clocks.activeClock.resetSize() }
                        .keyboardShortcut("0", modifiers: [.command])
                }
                Menu("Color") {
                    Text("Standard Colors")
                    ForEach(ClockMenus.namedColors.indices, id: \.self) { idx in
                        Button(ClockMenus.namedColors[idx]) {
                            clocks.activeClock.config.namedColorIndex = idx
                            clocks.activeClock.config.useNamedColor = true
                        }
                    }
                    Divider()
                    Button("Use 64-Color Wheel") { clocks.activeClock.config.useNamedColor = false }
                }
                Menu("Background Opacity") {
                    Button("Increase") { active(\.backgroundOpacity) { min($0 + 0.05, 1.0) } }
                    Button("Decrease") { active(\.backgroundOpacity) { max($0 - 0.05, 0.0) } }
                    Button("Reset") { clocks.activeClock.config.backgroundOpacity = 0.25 }
                }
                Menu("Rotation") {
                    Button("Rotate 90°") { clocks.activeClock.config.rotation = 90.0 }
                    Button("Rotate 180°") { clocks.activeClock.config.rotation = 180.0 }
                    Button("Rotate 270°") { clocks.activeClock.config.rotation = 270.0 }
                    Button("Reset") { clocks.activeClock.config.rotation = 0.0 }
                }

                Divider()
                Button("Center Window") { clocks.center(clocks.activeClock) }
                Button("Fit Window to Content") {
                    let clock = clocks.activeClock
                    guard let window = clocks.window(for: clock) else { return }
                    let size = ClockLayout.desiredWindowSize(for: clock.config)
                    window.setContentSize(size)
                    // Hidden debug: copy the size breakdown to the clipboard
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(ClockLayout.debugDescription(for: clock.config, finalSize: size, actualContentSize: window.contentLayoutRect.size), forType: .string)
                }

                Divider()
                Toggle("Use weird 12-hour clock format (am/pm)", isOn: activeBinding(\.use12HourClock))
                Divider()
                Picker("Fractional seconds", selection: activeBinding(\.fractionDigits)) {
                    Text("None").tag(0)
                    Text(".1").tag(1)
                    Text(".2").tag(2)
                }
                Divider()
                Picker("Time Zone", selection: activeBinding(\.timeZoneIdentifier)) {
                    TimeZonePickerOptions(current: clocks.activeClock.config.timeZoneIdentifier)
                }
                Picker("Show Time Zone", selection: activeBinding(\.timeZoneLabelStyle)) {
                    ForEach(TimeZoneLabelStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                Button("Name Clock…") { ClockMenus.promptForName(clocks.activeClock) }
            }

            CommandMenu("Settings") {
                Toggle("Always on top", isOn: activeBinding(\.isAlwaysOnTop))
                    .disabled(settings.shareFriendlyWindow)
                Toggle("Show in menu bar (hide Dock)", isOn: $settings.showInMenuBar)
                Toggle("Use standard window (screen sharing)", isOn: $settings.shareFriendlyWindow)
                Toggle(isOn: $settings.pauseOnGlobalClickEnabled) {
                    Text("Pause \(Int(round(settings.pauseOnGlobalClickDuration * 1000))) ms on mouse click (global)")
                }
                Divider()
                Button("Copy current time") { clocks.activeClock.copyCurrentTime() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])

                // Merged from "Time Sync"
                Divider()
                Button("Check Now") { timeSync.checkNow(alwaysNotify: true) }
                Toggle("Hourly check", isOn: $settings.ntpHourlyCheckEnabled)
                Divider()
                Picker("Server", selection: $settings.ntpServerHost) {
                    ForEach(settings.ntpServers, id: \.self) { server in
                        Text(server).tag(server)
                    }
                }
                Divider()
                if let offset = timeSync.lastOffsetMs, let ab = timeSync.lastAheadBehind, let host = timeSync.lastServerHost {
                    if let addr = timeSync.lastServerAddress {
                        Text("Last: \(offset) ms \(ab) via \(host) [\(addr)]")
                    } else {
                        Text("Last: \(offset) ms \(ab) via \(host)")
                    }
                }
                if let checked = timeSync.lastCheckedAt {
                    Text("Last time check: \(formattedTimestamp(checked))")
                } else {
                    Text("Last time check: —")
                }
            }
        }
    }

    /// A binding to one setting of the clock menu commands act on.
    private func activeBinding<T>(_ keyPath: WritableKeyPath<ClockConfig, T>) -> Binding<T> {
        Binding(
            get: { clocks.activeClock.config[keyPath: keyPath] },
            set: { clocks.activeClock.config[keyPath: keyPath] = $0 }
        )
    }

    private func active<T>(_ keyPath: WritableKeyPath<ClockConfig, T>, _ transform: (T) -> T) {
        let clock = clocks.activeClock
        clock.config[keyPath: keyPath] = transform(clock.config[keyPath: keyPath])
    }

    /// A short date + medium time string in the system time zone.
    private func formattedTimestamp(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateStyle = .short
        df.timeStyle = .medium
        return df.string(from: date)
    }
}

/// Picker rows for every time zone choice (system, presets, one per GMT offset), plus the
/// current value if it isn't otherwise listed.
struct TimeZonePickerOptions: View {
    var current: String

    var body: some View {
        Text(TimeZoneOptions.systemName()).tag("system")
        ForEach(TimeZoneOptions.quick, id: \.id) { opt in
            Text(opt.name).tag(opt.id)
        }
        ForEach(TimeZoneOptions.byOffset(), id: \.id) { opt in
            Text(opt.name).tag(opt.id)
        }
        if !TimeZoneOptions.isListed(current) {
            Text(current).tag(current)
        }
    }
}

private extension View {
    /// Lays out a Settings tab in a fixed-size, top-aligned pane.
    func settingsPane() -> some View {
        padding(20)
            .frame(width: 560, height: 380, alignment: .topLeading)
    }
}
