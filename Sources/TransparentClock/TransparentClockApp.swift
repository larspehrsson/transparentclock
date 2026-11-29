import SwiftUI
import AppKit

@main
struct TransparentClockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var settings = SettingsManager.shared

    @StateObject private var timeSync = TimeSyncManager()
    @StateObject private var clickPause = ClickPauseManager()
    @StateObject private var menuBarController = MenuBarController()

    var body: some Scene {
        WindowGroup {
            ContentView(clickPause: clickPause)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didFinishLaunchingNotification)) { _ in
                    // Configure and run initial time sync check
                    timeSync.hourlyCheckEnabled = settings.ntpHourlyCheckEnabled
                    timeSync.serverHost = settings.ntpServerHost
                    timeSync.thresholdSeconds = settings.ntpThresholdSeconds
                    timeSync.checkNow(alwaysNotify: false)

                    // Apply initial window, run mode, and pause-on-click settings
                    applyWindowAndRunMode()
                    clickPause.setPauseDuration(settings.pauseOnGlobalClickDuration)
                    clickPause.setEnabled(settings.pauseOnGlobalClickEnabled)

                    // Initial size and presentation options
                    if let window = NSApplication.shared.windows.first {
                        if !settings.shareFriendlyWindow {
                            let size = Self.desiredWindowSize(for: settings.fontSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                            Self.setContentSizePreservingOrigin(window, size)
                        }
                        NSApp.presentationOptions = NSApp.presentationOptions.subtracting([.autoHideMenuBar])
                    }

                    // Hide the default "View" menu when in transparent mode
                    DispatchQueue.main.async {
                        if let mainMenu = NSApp.mainMenu,
                           let viewItem = mainMenu.item(withTitle: "View") {
                            viewItem.isHidden = !settings.shareFriendlyWindow
                        }
                    }
                }
        }
        .commands {
            // Remove default “New Window” (Cmd+N) to prevent spawning
            // standard opaque windows that don’t carry our styling.
            CommandGroup(replacing: .newItem) { }

            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton()
            }

            CommandMenu("Appearance") {
                Menu("Size") {
                    Button("Increase") { settings.fontSize = min(settings.fontSize + 2.0, 400.0) }
                        .keyboardShortcut("=", modifiers: [.command])
                    Button("Decrease") { settings.fontSize = max(settings.fontSize - 2.0, 12.0) }
                        .keyboardShortcut("-", modifiers: [.command])
                    Button("Reset") { settings.fontSize = 60.0 }
                        .keyboardShortcut("0", modifiers: [.command])
                }
                Menu("Color") {
                    Text("Standard Colors")
                    ForEach(standardColorNames.indices, id: \.self) { idx in
                        Button(standardColorNames[idx]) {
                            settings.namedColorIndex = idx
                            settings.useNamedColor = true
                        }
                    }
                    Divider()
                    Button("Use 64-Color Wheel") { settings.useNamedColor = false }
                }
                Menu("Background Opacity") {
                    Button("Increase") { settings.backgroundOpacity = min(settings.backgroundOpacity + 0.05, 1.0) }
                    Button("Decrease") { settings.backgroundOpacity = max(settings.backgroundOpacity - 0.05, 0.0) }
                    Button("Reset") { settings.backgroundOpacity = 0.25 }
                }
                Menu("Rotation") {
                    Button("Rotate 90°") { settings.rotation = 90.0 }
                    Button("Rotate 180°") { settings.rotation = 180.0 }
                    Button("Rotate 270°") { settings.rotation = 270.0 }
                    Button("Reset") { settings.rotation = 0.0 }
                }

                Divider()
                Button("Center Window") {
                    if let window = NSApplication.shared.windows.first {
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
                        // Clear persisted origin so we don't force old off-screen coords
                        settings.windowOriginSaved = false
                        settings.windowOriginX = .nan
                        settings.windowOriginY = .nan
                    }
                }
                Button("Fit Window to Content") {
                    if let window = NSApplication.shared.windows.first {
                        let size = Self.desiredWindowSize(
                            for: settings.fontSize,
                            use12HourClock: settings.use12HourClock,
                            fractionDigits: settings.fractionDigits,
                            rotation: settings.rotation
                        )
                        window.setContentSize(size)
                        // Capture actual content size after resizing
                        let actual = window.contentLayoutRect.size
                        Self.copySizeDebugToClipboard(
                            fontSize: settings.fontSize,
                            use12HourClock: settings.use12HourClock,
                            fractionDigits: settings.fractionDigits,
                            rotation: settings.rotation,
                            finalSize: size,
                            actualContentSize: actual
                        )
                    }
                }
                // Hidden debug: use Fit Window to Content to copy size breakdown to clipboard
                
                // Merged from "Format"
                Divider()
                Toggle("Use weird 12-hour clock format (am/pm)", isOn: $settings.use12HourClock)
                Divider()
                Picker("Fractional seconds", selection: $settings.fractionDigits) {
                    Text("None").tag(0)
                    Text(".1").tag(1)
                    Text(".2").tag(2)
                }
                Divider()
                let systemTZName = "System (\(TimeZone.current.identifier))"
                Picker("Time Zone", selection: $settings.timeZoneIdentifier) {
                    Text(systemTZName).tag("system")
                    ForEach(timeZoneQuickOptions.indices, id: \.self) { idx in
                        let opt = timeZoneQuickOptions[idx]
                        Text(opt.name).tag(opt.id)
                    }
                    ForEach(timeZoneOffsetOptions.indices, id: \.self) { idx in
                        let opt = timeZoneOffsetOptions[idx]
                        Text(opt.name).tag(opt.id)
                    }
                }
            }

            CommandMenu("Settings") {
                Toggle("Always on top", isOn: $settings.isAlwaysOnTop)
                    .onChange(of: settings.isAlwaysOnTop) { _ in applyWindowAndRunMode() }
                Toggle("Show in menu bar (hide Dock)", isOn: $settings.showInMenuBar)
                    .onChange(of: settings.showInMenuBar) { _ in applyWindowAndRunMode() }
                Toggle("Use standard window (screen sharing)", isOn: $settings.shareFriendlyWindow)
                    .onChange(of: settings.shareFriendlyWindow) { _ in applyWindowAndRunMode() }
                Toggle(isOn: $settings.pauseOnGlobalClickEnabled) {
                    Text("Pause \(Int(round(settings.pauseOnGlobalClickDuration * 1000))) ms on mouse click (global)")
                }
                    .onChange(of: settings.pauseOnGlobalClickEnabled) { newValue in
                        clickPause.setEnabled(newValue)
                    }
                Divider()
                Button("Copy current time") {
                    var fmt = settings.use12HourClock ? "h:mm:ss" : "HH:mm:ss"
                    let frac = max(0, min(2, settings.fractionDigits))
                    if frac > 0 { fmt += "." + String(repeating: "S", count: frac) }
                    if settings.use12HourClock { fmt += " a" }
                    let df = DateFormatter()
                    df.dateFormat = fmt
                    df.locale = Locale(identifier: "en_US_POSIX")
                    if settings.timeZoneIdentifier == "system" { df.timeZone = .current } else { df.timeZone = TimeZone(identifier: settings.timeZoneIdentifier) ?? .current }
                    let s = df.string(from: Date())
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(s, forType: .string)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])

                // Merged from "Time Sync"
                Divider()
                Button("Check Now") { timeSync.checkNow(alwaysNotify: true) }
                Toggle("Hourly check", isOn: $settings.ntpHourlyCheckEnabled)
                    .onChange(of: settings.ntpHourlyCheckEnabled) { value in
                        timeSync.hourlyCheckEnabled = value
                    }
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
                            .foregroundColor(.secondary)
                    } else {
                        Text("Last: \(offset) ms \(ab) via \(host)")
                            .foregroundColor(.secondary)
                    }
                }
                if let checked = timeSync.lastCheckedAt {
                    Text("Last time check: \(formattedTimestamp(checked))")
                        .foregroundColor(.secondary)
                } else {
                    Text("Last time check: —")
                        .foregroundColor(.secondary)
                }
            }
        }
        Settings {
            // Every pane shares one fixed size so the window doesn't jump when switching tabs.
            TabView {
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
        .onChange(of: settings.fontSize) { newSize in
            // In share-friendly windowed mode, resizing controls the font; avoid resizing the window.
            // Otherwise, keep current behavior of matching the window to the selected font size.
            if !settings.shareFriendlyWindow {
                if let window = NSApplication.shared.windows.first {
                    let size = Self.desiredWindowSize(for: newSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                    Self.setContentSizePreservingOrigin(window, size)
                }
            }
        }
        .onChange(of: settings.use12HourClock) { _ in
            if !settings.shareFriendlyWindow {
                if let window = NSApplication.shared.windows.first {
                    let size = Self.desiredWindowSize(for: settings.fontSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                    Self.setContentSizePreservingOrigin(window, size)
                }
            }
        }
        .onChange(of: settings.ntpThresholdSeconds) { newValue in
            timeSync.thresholdSeconds = newValue
        }
        .onChange(of: settings.ntpServerHost) { newHost in
            timeSync.serverHost = newHost
        }
        .onChange(of: settings.isAlwaysOnTop) { _ in applyWindowAndRunMode() }
        .onChange(of: settings.showInMenuBar) { _ in applyWindowAndRunMode() }
        .onChange(of: settings.pauseOnGlobalClickEnabled) { newValue in
            clickPause.setEnabled(newValue)
        }
        .onChange(of: settings.pauseOnGlobalClickDuration) { newValue in
            clickPause.setPauseDuration(newValue)
        }
    }

    /// Computes a reasonable window content size for a given clock font size.
    /// - Parameter fontSize: The desired clock font size in points.
    /// - Returns: An `NSSize` large enough to render the sample time plus padding.
    static func desiredWindowSize(for fontSize: Double, use12HourClock: Bool, fractionDigits: Int, rotation: Double) -> NSSize {
        // Clamp to sane bounds and use monospaced digits font for measurement
        let clamped = max(6.0, min(400.0, fontSize.isFinite ? fontSize : 60.0))
        // Match SwiftUI's .system(size:).monospaced() while guarding against rare failures
        // to vend a monospaced font descriptor by falling back to a fixed-pitch variant.
        let font = clockMeasurementFont(ofSize: CGFloat(clamped))
        // Build a sample string matching the current format, including fractional seconds
        let frac = max(0, min(2, fractionDigits))
        var sample = use12HourClock ? "12:00:00" : "20:00:00"
        if frac > 0 { sample += "." + String(repeating: "0", count: frac) }
        if use12HourClock { sample += " PM" }
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let size = (sample as NSString).size(withAttributes: attributes)
        // Base padding used by the SwiftUI Text. We use smaller pre-rotation vertical padding
        // when rotated so the visual thickness (after rotation) is slim.
        let isVertical = (rotation == 90 || rotation == 270)
        let horizontalPadding: CGFloat = isVertical ? 6 : 12
        let verticalPadding: CGFloat = isVertical ? 4 : 12
        // Safety margins to absorb layout rounding and font metric variance.
        let extraWidth: CGFloat = 14
        let extraHeight: CGFloat = isVertical ? 4 : 6
        // Expand the unrotated text size by padding and small safety margins.
        let paddedWidth = size.width + horizontalPadding * 2 + extraWidth 
        let paddedHeight = size.height + verticalPadding * 2 + extraHeight
        if isVertical {
            // Swap dimensions for 90/270 degrees: visual width becomes unrotated height.
            return NSSize(width: ceil(paddedHeight), height: ceil(paddedWidth))
        }
        return NSSize(width: ceil(paddedWidth), height: ceil(paddedHeight))
    }

    /// Sets the content size while preserving the window's frame origin to avoid drift near screen edges.
    static func setContentSizePreservingOrigin(_ window: NSWindow, _ contentSize: NSSize) {
        var frame = window.frame
        // For borderless overlay windows, content rect ~= frame size. Using contentLayoutRect for accuracy.
        let currentContent = window.contentLayoutRect.size
        let deltaW = contentSize.width - currentContent.width
        let deltaH = contentSize.height - currentContent.height
        frame.size.width += deltaW
        frame.size.height += deltaH
        window.setFrame(frame, display: true)
    }
    
    // Notification debug removed per request; clipboard debug retained.
    
    /// Copies a size debug string to the clipboard instead of posting a notification.
    private static func copySizeDebugToClipboard(fontSize: Double, use12HourClock: Bool, fractionDigits: Int, rotation: Double, finalSize: NSSize, actualContentSize: NSSize?) {
        let clamped = max(6.0, min(400.0, fontSize.isFinite ? fontSize : 60.0))
        let font = clockMeasurementFont(ofSize: CGFloat(clamped))
        let frac = max(0, min(2, fractionDigits))
        var sample = use12HourClock ? "12:00:00" : "20:00:00"
        if frac > 0 { sample += "." + String(repeating: "0", count: frac) }
        if use12HourClock { sample += " PM" }
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let measured = (sample as NSString).size(withAttributes: attributes)
        let isVertical = (rotation == 90 || rotation == 270)
        let hPad: CGFloat = isVertical ? 6 : 12
        let vPad: CGFloat = isVertical ? 4 : 12
        let extraW: CGFloat = 14
        let extraH: CGFloat = isVertical ? 4 : 6
        let paddedW = measured.width + hPad * 2 + extraW
        let paddedH = measured.height + vPad * 2 + extraH
        var body = "rotation=\(Int(rotation))\n" +
                   String(format: "measured: %.1fw × %.1fh\n", measured.width, measured.height) +
                   "padding: h=\(Int(hPad*2)) v=\(Int(vPad*2)) extras: w=\(Int(extraW)) h=\(Int(extraH))\n" +
                   String(format: "padded: %.1fw × %.1fh (swapped=%@)\n", paddedW, paddedH, isVertical ? "yes" : "no") +
                   String(format: "final: %.0f × %.0f", finalSize.width, finalSize.height)
        if let actual = actualContentSize {
            body += String(format: "\nactual content: %.0f × %.0f", actual.width, actual.height)
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(body, forType: .string)
    }

    /// Provides the monospaced font used for measurement, falling back to safe options when needed.
    private static func clockMeasurementFont(ofSize size: CGFloat) -> NSFont {
        let sanitized = size.isFinite ? max(6.0, min(400.0, Double(size))) : 60.0
        let targetSize = CGFloat(sanitized)
        let base = NSFont.systemFont(ofSize: targetSize, weight: .regular)
        if let descriptor = base.fontDescriptor.withDesign(.monospaced),
           let mono = NSFont(descriptor: descriptor, size: targetSize) {
            return mono
        }
        if let fixed = NSFont.userFixedPitchFont(ofSize: targetSize) {
            return fixed
        }
        return base
    }

    /// Computes a font size that best fits the given window content size,
    /// using the same sizing model as `desiredWindowSize(for:)`.
    /// - Parameter contentSize: The window's content size.
    /// - Returns: A font size that fits within the provided size.
    static func fontSize(fitting contentSize: NSSize, fractionDigits: Int) -> Double {
        let safe = NSSize(width: max(0, contentSize.width - 2.0), height: max(0, contentSize.height - 2.0))

        // Calculate font size based on width
        var lowW: Double = 12.0
        var highW: Double = 400.0
        for _ in 0..<18 {
            let mid = (lowW + highW) / 2.0
            let sz = desiredWindowSize(for: mid, use12HourClock: SettingsManager.shared.use12HourClock, fractionDigits: fractionDigits, rotation: SettingsManager.shared.rotation)
            if sz.width <= safe.width {
                lowW = mid
            } else {
                highW = mid
            }
        }

        // Calculate font size based on height
        var lowH: Double = 12.0
        var highH: Double = 400.0
        for _ in 0..<18 {
            let mid = (lowH + highH) / 2.0
            let sz = desiredWindowSize(for: mid, use12HourClock: SettingsManager.shared.use12HourClock, fractionDigits: fractionDigits, rotation: SettingsManager.shared.rotation)
            if sz.height <= safe.height {
                lowH = mid
            } else {
                highH = mid
            }
        }

        let finalSize = min(lowW, lowH)
        return (finalSize * 10.0).rounded() / 10.0
    }

    private var standardColorNames: [String] {
        [
            "Black", "White", "Gray", "Brown",
            "Red", "Orange", "Yellow", "Green",
            "Mint", "Teal", "Cyan", "Blue",
            "Indigo", "Purple", "Pink"
        ]
    }

    /// Formats a timestamp using the currently selected time zone setting.
    /// - Parameter date: The date to format.
    /// - Returns: A short date + medium time string.
    private func formattedTimestamp(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateStyle = .short
        df.timeStyle = .medium
        if settings.timeZoneIdentifier == "system" {
            df.timeZone = .current
        } else {
            df.timeZone = TimeZone(identifier: settings.timeZoneIdentifier) ?? .current
        }
        return df.string(from: date)
    }

    private var timeZoneQuickOptions: [(name: String, id: String)] {
        [
            ("UTC (GMT)", "UTC"),
            ("Portland/US", "America/Los_Angeles"),
            ("US/Eastern", "America/New_York"),
            ("London/UK", "Europe/London"),
            ("Europe/Paris", "Europe/Paris"),
            ("Asia/Tokyo", "Asia/Tokyo"),
            ("Australia/Sydney", "Australia/Sydney"),
            ("Australia/Eucla (CWT)", "Australia/Eucla")
        ]
    }

    // One representative city per unique GMT offset
    private var timeZoneOffsetOptions: [(name: String, id: String)] {
        let date = Date()
        var byOffset: [Int: String] = [:]
        for id in TimeZone.knownTimeZoneIdentifiers {
            guard let tz = TimeZone(identifier: id) else { continue }
            let offset = tz.secondsFromGMT(for: date)
            if let existing = byOffset[offset] {
                // Prefer region-based identifiers over Etc/*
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
        let pairs = byOffset
            .map { (offset: $0.key, id: $0.value) }
            .sorted { $0.offset < $1.offset }
            .map { pair -> (name: String, id: String) in
                let label = offsetLabel(pair.offset)
                let city = pair.id
                return ("\(label) – \(city)", city)
            }
        return pairs
    }

    /// Configures window style and application run mode based on current settings.
    /// This ensures that the app behaves correctly for screen sharing and general use.
    private func applyWindowAndRunMode() {
        // When share-friendly window is on, force regular application mode.
        // Otherwise, respect the user's menu bar preference.
        let wantsAccessory = settings.shareFriendlyWindow ? false : settings.showInMenuBar

        DispatchQueue.main.async {
            // Configure window appearance
            if let window = NSApplication.shared.windows.first {
                if settings.shareFriendlyWindow {
                    window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
                    window.titleVisibility = .visible
                    window.titlebarAppearsTransparent = false
                    window.hasShadow = true
                    window.isOpaque = true
                    window.backgroundColor = NSColor.windowBackgroundColor
                    window.isMovableByWindowBackground = false
                    // Ensure it’s a normal-level, properly titled window so meeting apps can list it
                    window.level = .normal
                    if window.title.isEmpty { window.title = "Transparent Clock" }
                } else {
                    window.isOpaque = false
                    window.backgroundColor = .clear
                    window.styleMask = [.borderless]
                    window.hasShadow = false
                    window.isMovableByWindowBackground = true
                    window.titlebarAppearsTransparent = true
                    window.level = settings.isAlwaysOnTop ? .floating : .normal
                }
                window.collectionBehavior = .canJoinAllSpaces
            }

            // Adjust activation policy
            let currentPolicy = NSApp.activationPolicy()
            let desiredPolicy: NSApplication.ActivationPolicy = wantsAccessory ? .accessory : .regular
            if currentPolicy != desiredPolicy {
                NSApp.setActivationPolicy(desiredPolicy)
            }

            // Manage menu bar icon and window visibility
            if wantsAccessory {
                self.menuBarController.start()
                if let window = NSApplication.shared.windows.first {
                    window.orderFrontRegardless()
                }
            } else {
                self.menuBarController.stop()
                if let window = NSApplication.shared.windows.first {
                    window.makeKeyAndOrderFront(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
            }

            // Hide or show the default View menu depending on window mode
            if let mainMenu = NSApp.mainMenu, let viewItem = mainMenu.item(withTitle: "View") {
                viewItem.isHidden = !self.settings.shareFriendlyWindow
            }
        }
    }
}

private extension View {
    /// Lays out a Settings tab in a fixed-size, top-aligned pane.
    func settingsPane() -> some View {
        padding(20)
            .frame(width: 500, height: 340, alignment: .topLeading)
    }
}
