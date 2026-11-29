import SwiftUI
import AppKit
import Combine

struct ContentView: View {
    @State private var time = Date()
    @State private var timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject var clickPause: ClickPauseManager

    private var updateInterval: TimeInterval {
        let fd = max(0, min(2, settings.fractionDigits))
        switch fd {
        case 0: return 1.0
        case 1: return 0.1
        default: return 0.01 // 2 decimals best-effort at 10ms
        }
    }

    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        // Build date format from settings
        let clampedFraction = max(0, min(2, settings.fractionDigits))
        var format = settings.use12HourClock ? "h:mm:ss" : "HH:mm:ss"
        if clampedFraction > 0 {
            format += "." + String(repeating: "S", count: clampedFraction)
        }
        if settings.use12HourClock { format += " a" }
        formatter.dateFormat = format
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if settings.timeZoneIdentifier == "system" {
            formatter.timeZone = .current
        } else {
            formatter.timeZone = TimeZone(identifier: settings.timeZoneIdentifier) ?? .current
        }
        return formatter
    }

    var body: some View {
        ZStack {
            // Full-window background in windowed mode
            if settings.shareFriendlyWindow {
                Color.black.opacity(settings.backgroundOpacity)
                    .ignoresSafeArea()
            }

            let ideal = TransparentClockApp.desiredWindowSize(
                for: settings.fontSize,
                use12HourClock: settings.use12HourClock,
                fractionDigits: settings.fractionDigits,
                rotation: settings.rotation
            )

            Text(dateFormatter.string(from: time))
                .font(.system(size: CGFloat(settings.fontSize)).monospaced())
                .monospacedDigit()
                .lineLimit(1)
                // Prevent pre-rotation compression to avoid truncation/ellipsis when rotated.
                .fixedSize(horizontal: true, vertical: true)
                .compositingGroup()
                .onReceive(timer) {
                    // If paused due to a global mouse click, hold the last shown time
                    if Date() >= clickPause.pausedUntil {
                        self.time = $0
                    }
                }
                // Slimmer padding when rotated makes the vertical bar less wide
                .padding(.horizontal, (settings.rotation == 90 || settings.rotation == 270) ? 6 : 12)
                .padding(.vertical, (settings.rotation == 90 || settings.rotation == 270) ? 4 : 12)
                .foregroundColor(currentColor)
                .background(
                    Group {
                        if settings.shareFriendlyWindow {
                            Color.clear
                        } else {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(settings.backgroundOpacity))
                        }
                    }
                )
                // Rotate after padding and background so the background follows orientation
                .rotationEffect(.degrees(settings.rotation))
                // Constrain the rotated view to the swapped content size so layout uses narrow width
                .frame(width: ideal.width, height: ideal.height)

            // Full-window drag/scroll handle over content so it captures events anywhere
            WindowDragHandle(onCommandScroll: { stepDelta in
                // Hold Command and scroll to adjust size in discrete steps
                // stepDelta is a smoothed +/-1 (or small integer) representing intent
                let step: Double = 1.0
                var target = settings.fontSize + Double(stepDelta) * step
                target = max(12.0, min(400.0, target))
                if let window = NSApplication.shared.windows.first {
                    if settings.shareFriendlyWindow {
                        // Fit within current window; if growing beyond fit, grow the window too
                        let contentSize = window.contentLayoutRect.size
                        let maxFit = TransparentClockApp.fontSize(fitting: contentSize, fractionDigits: settings.fractionDigits)
                        if target > maxFit + 0.01 {
                            let newWinSize = TransparentClockApp.desiredWindowSize(for: target, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                            window.setContentSize(newWinSize)
                        }
                    } else {
                        // In overlay mode, always match the window to the chosen font size, keeping origin
                        let size = TransparentClockApp.desiredWindowSize(for: target, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                        TransparentClockApp.setContentSizePreservingOrigin(window, size)
                    }
                }
                if abs(target - settings.fontSize) > 0.001 {
                    settings.fontSize = target
                }
            }, onOptionScroll: { direction in
                // Hold Option and scroll to cycle through colors
                let total = 64
                // Switch to wheel-based palette if currently using named color
                if settings.useNamedColor { settings.useNamedColor = false }
                let next = (settings.namedColorIndex + direction + total) % total
                if next != settings.namedColorIndex { settings.namedColorIndex = next }
            }, onControlScroll: { deltaY in
                // Hold Control and scroll to adjust background opacity
                let step = 0.01
                let newOpacity = max(0.0, min(1.0, settings.backgroundOpacity + Double(deltaY) * step))
                if abs(newOpacity - settings.backgroundOpacity) > 0.0001 { settings.backgroundOpacity = newOpacity }
            }, onDoubleClick: {
                // Copy the currently displayed time string to clipboard using this view's formatter
                let string = dateFormatter.string(from: time)
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(string, forType: .string)
            })
            .frame(maxWidth: CGFloat.infinity, maxHeight: CGFloat.infinity)
            .ignoresSafeArea()
        }
        .frame(maxWidth: CGFloat.infinity, maxHeight: CGFloat.infinity, alignment: .center)
        // Ensure any window hosting this view is configured correctly
        .background(WindowConfigurator())
        .onAppear {
            // Initialize timer according to current precision
            timer = Timer.publish(every: updateInterval, on: .main, in: .common).autoconnect()
        }
        .onChange(of: settings.fractionDigits) { _ in
            // Recreate timer when precision changes to reduce CPU usage
            timer.upstream.connect().cancel()
            timer = Timer.publish(every: updateInterval, on: .main, in: .common).autoconnect()
        }
        .onChange(of: settings.rotation) { _ in
            // In standard window mode, keep current window size and refit the font.
            // In overlay mode, resize the window to match content.
            if let window = NSApplication.shared.windows.first {
                if settings.shareFriendlyWindow {
                    let target = window.contentLayoutRect.size
                    let fit = TransparentClockApp.fontSize(fitting: target, fractionDigits: settings.fractionDigits)
                    if abs(fit - settings.fontSize) > 0.01 { settings.fontSize = fit }
                } else {
                    let desired = TransparentClockApp.desiredWindowSize(for: settings.fontSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
                    TransparentClockApp.setContentSizePreservingOrigin(window, desired)
                }
            }
        }
    }

    private var currentColor: Color {
        if settings.useNamedColor {
            return Self.namedColor(for: settings.namedColorIndex)
        } else {
            return Self.color(for: settings.namedColorIndex)
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView(clickPause: ClickPauseManager())
    }
}

// MARK: - Window Drag + Command-Scroll Handle

struct WindowDragHandle: NSViewRepresentable {
    typealias NSViewType = DraggingNSView

    var onCommandScroll: (CGFloat) -> Void
    var onOptionScroll: (Int) -> Void
    var onControlScroll: (CGFloat) -> Void
    var onDoubleClick: () -> Void

    /// Creates a coordinator that forwards scroll gestures to the SwiftUI callbacks.
    /// - Returns: A configured `Coordinator` instance.
    func makeCoordinator() -> Coordinator {
        Coordinator(onCommandScroll: onCommandScroll, onOptionScroll: onOptionScroll, onControlScroll: onControlScroll, onDoubleClick: onDoubleClick)
    }

    /// Builds the underlying NSView that captures drag and scroll events.
    /// - Parameter context: The representable context.
    /// - Returns: A transparent `DraggingNSView` covering the window.
    func makeNSView(context: Context) -> DraggingNSView {
        let view = DraggingNSView()
        view.coordinator = context.coordinator
        return view
    }

    /// Keeps the view's coordinator in sync with SwiftUI state.
    /// - Parameters:
    ///   - nsView: The existing `DraggingNSView` instance.
    ///   - context: The representable context.
    func updateNSView(_ nsView: DraggingNSView, context: Context) {
        nsView.coordinator = context.coordinator
    }

    final class Coordinator {
        var onCommandScroll: (CGFloat) -> Void
        var onOptionScroll: (Int) -> Void
        var onControlScroll: (CGFloat) -> Void
        var onDoubleClick: () -> Void
        /// Initializes the coordinator with gesture handlers.
        /// - Parameters:
        ///   - onCommandScroll: Called with delta Y when Command+scroll occurs.
        ///   - onOptionScroll: Called with +/- steps when Option+scroll occurs.
        ///   - onControlScroll: Called with delta Y when Control+scroll occurs.
        init(onCommandScroll: @escaping (CGFloat) -> Void, onOptionScroll: @escaping (Int) -> Void, onControlScroll: @escaping (CGFloat) -> Void, onDoubleClick: @escaping () -> Void) {
            self.onCommandScroll = onCommandScroll
            self.onOptionScroll = onOptionScroll
            self.onControlScroll = onControlScroll
            self.onDoubleClick = onDoubleClick
        }
    }

    final class DraggingNSView: NSView {
        var coordinator: Coordinator?
        private var commandScrollAccumulator: CGFloat = 0

        /// Creates the view with a clear background.
        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.backgroundColor = NSColor.clear.cgColor
        }

        /// Creates the view from Interface Builder with a clear background.
        required init?(coder: NSCoder) {
            super.init(coder: coder)
            wantsLayer = true
            layer?.backgroundColor = NSColor.clear.cgColor
        }

        /// Accepts all mouse events so the entire window area can be dragged.
        override func hitTest(_ point: NSPoint) -> NSView? {
            // Accept all mouse events to allow dragging anywhere in the window's content area
            return self
        }

        /// Begins a window drag when the user clicks anywhere on the view.
        override func mouseDown(with event: NSEvent) {
            if event.clickCount >= 2 {
                coordinator?.onDoubleClick()
                return
            }
            window?.performDrag(with: event)
        }

        /// Routes scroll events to the appropriate callback based on modifier keys.
        /// - Parameter event: The scroll wheel event.
        override func scrollWheel(with event: NSEvent) {
            let flags = event.modifierFlags
            let hasCommand = flags.contains(.command)
            let hasOption = flags.contains(.option)
            let hasShift = flags.contains(.shift)
            let hasControl = flags.contains(.control)
            if hasCommand && !hasOption {
                // Ignore momentum to avoid oscillation after gesture ends
                if !event.momentumPhase.isEmpty { return }
                var dy: CGFloat = event.hasPreciseScrollingDeltas ? CGFloat(event.scrollingDeltaY) : CGFloat(event.deltaY)
                // Normalize for natural scrolling so up always increases
                if event.isDirectionInvertedFromDevice { dy = -dy }
                // Accumulate and emit discrete steps for stability
                commandScrollAccumulator += dy
                let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 10.0 : 1.0
                while abs(commandScrollAccumulator) >= threshold {
                    let step = commandScrollAccumulator > 0 ? 1 : -1
                    coordinator?.onCommandScroll(CGFloat(step))
                    commandScrollAccumulator -= CGFloat(step) * threshold
                }
            } else if hasOption && !hasCommand {
                let dy: CGFloat = event.hasPreciseScrollingDeltas ? CGFloat(event.scrollingDeltaY) : CGFloat(event.deltaY)
                let direction = dy > 0 ? 1 : (dy < 0 ? -1 : 0)
                let step = hasShift ? 8 : 1
                if direction != 0 { coordinator?.onOptionScroll(direction * step) }
            } else if hasControl && !hasCommand && !hasOption {
                let dy: CGFloat = event.hasPreciseScrollingDeltas ? CGFloat(event.scrollingDeltaY) : CGFloat(event.deltaY)
                coordinator?.onControlScroll(dy)
            } else {
                super.scrollWheel(with: event)
            }
        }
    }
}

// MARK: - Color Palette

extension ContentView {
    private static let palette: [Color] = {
        let count = 64
        return (0..<count).map { i in
            Color(hue: Double(i) / Double(count), saturation: 0.9, brightness: 1.0)
        }
    }()

    /// Returns a color from the 64-step hue palette, wrapping the index.
    /// - Parameter index: Any integer; negative values are supported.
    /// - Returns: A `Color` from the cyclic palette.
    static func color(for index: Int) -> Color {
        let i = ((index % palette.count) + palette.count) % palette.count
        return palette[i]
    }

    private static let namedPalette: [(name: String, color: Color)] = [
        ("Black", .black),
        ("White", .white),
        ("Gray", .gray),
        ("Brown", .brown),
        ("Red", .red),
        ("Orange", .orange),
        ("Yellow", .yellow),
        ("Green", .green),
        ("Mint", .mint),
        ("Teal", .teal),
        ("Cyan", .cyan),
        ("Blue", .blue),
        ("Indigo", .indigo),
        ("Purple", .purple),
        ("Pink", .pink)
    ]

    /// Returns one of the standard named colors, wrapping the index.
    /// - Parameter index: Any integer; negative values are supported.
    /// - Returns: A `Color` from the named palette.
    static func namedColor(for index: Int) -> Color {
        let i = ((index % namedPalette.count) + namedPalette.count) % namedPalette.count
        return namedPalette[i].color
    }
}

// MARK: - Window Configurator

struct WindowConfigurator: NSViewRepresentable {
    @ObservedObject private var settings = SettingsManager.shared

    final class ConfigView: NSView {
        var resizeObserver: Any?
        deinit {
            if let obs = resizeObserver { NotificationCenter.default.removeObserver(obs) }
        }
    }

    /// Creates an empty, transparent NSView used to access and configure the window.
    /// - Parameter context: The representable context.
    /// - Returns: A clear `NSView` placeholder.
    func makeNSView(context: Context) -> NSView {
        let view = ConfigView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        return view
    }

    /// Applies window configuration when the representable updates.
    /// - Parameters:
    ///   - nsView: The hosted AppKit view.
    ///   - context: The representable context.
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            configure(window)

            // In share-friendly (windowed) mode, update font size as the window is resized
            if let cfg = nsView as? ConfigView {
                if settings.shareFriendlyWindow {
                    if cfg.resizeObserver == nil {
                        cfg.resizeObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { _ in
                            let size = window.contentLayoutRect.size
                            let newSize = TransparentClockApp.fontSize(fitting: size, fractionDigits: settings.fractionDigits)
                            if abs(newSize - settings.fontSize) > 0.01 {
                                settings.fontSize = newSize
                            }
                        }
                    }
                } else {
                    // Not in share mode; remove resize observer if present
                    if let obs = cfg.resizeObserver {
                        NotificationCenter.default.removeObserver(obs)
                        cfg.resizeObserver = nil
                    }
                }
            }
            // Track window moves in overlay mode to persist precise origin across restarts
            if !settings.shareFriendlyWindow {
                NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: window, queue: .main) { _ in
                    let origin = window.frame.origin
                    settings.windowOriginX = Double(origin.x)
                    settings.windowOriginY = Double(origin.y)
                    settings.windowOriginSaved = true
                }
            }
        }
    }

    /// Configures the host window based on share-friendly or overlay mode.
    /// - Parameter window: The window to configure.
    private func configure(_ window: NSWindow) {
        if settings.shareFriendlyWindow {
            // Standard titled window that shows up in screen sharing pickers
            window.styleMask = [.titled, .closable,.miniaturizable, .resizable]
            window.titleVisibility = .visible
            window.titlebarAppearsTransparent = false
            window.hasShadow = true
            window.isOpaque = true
            window.backgroundColor = NSColor.windowBackgroundColor
            window.isMovableByWindowBackground = false
            window.level = .normal
            // Allow very small/narrow windows in standard mode
            window.contentMinSize = NSSize(width: 16, height: 16)
            window.minSize = NSSize(width: 100, height: 60)
            if window.title.isEmpty { window.title = "Transparent Clock" }
            // In share-friendly mode, allow font size <= what fits. Clamp only if too large.
            let target = window.contentLayoutRect.size
            let maxFit = TransparentClockApp.fontSize(fitting: target, fractionDigits: settings.fractionDigits)
            if settings.fontSize > maxFit + 0.01 {
                settings.fontSize = maxFit
            }
        } else {
            // Borderless transparent overlay for the classic look
            window.isOpaque = false
            window.backgroundColor = .clear
            window.styleMask = [.borderless]
            window.hasShadow = false
            window.isMovableByWindowBackground = true
            window.level = settings.isAlwaysOnTop ? .floating : .normal
            // Restore saved origin if available
            if settings.windowOriginSaved, !settings.windowOriginX.isNaN, !settings.windowOriginY.isNaN {
                window.setFrameOrigin(NSPoint(x: settings.windowOriginX, y: settings.windowOriginY))
            }
            let size = TransparentClockApp.desiredWindowSize(for: settings.fontSize, use12HourClock: settings.use12HourClock, fractionDigits: settings.fractionDigits, rotation: settings.rotation)
            TransparentClockApp.setContentSizePreservingOrigin(window, size)
        }
    }
}
