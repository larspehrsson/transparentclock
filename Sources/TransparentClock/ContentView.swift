import SwiftUI
import AppKit
import Combine

struct ContentView: View {
    @State private var time = Date()
    @State private var timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
    @ObservedObject var clock: Clock
    @ObservedObject var clickPause: ClickPauseManager
    @ObservedObject private var settings = SettingsManager.shared

    private var config: ClockConfig { clock.config }

    private var updateInterval: TimeInterval {
        switch max(0, min(2, config.fractionDigits)) {
        case 0: return 1.0
        case 1: return 0.1
        default: return 0.01 // 2 decimals best-effort at 10ms
        }
    }

    private var isVertical: Bool { ClockLayout.isVertical(config.rotation) }

    var body: some View {
        ZStack {
            // Full-window background in windowed mode
            if settings.shareFriendlyWindow {
                Color.black.opacity(config.backgroundOpacity)
                    .ignoresSafeArea()
            }

            let ideal = ClockLayout.desiredWindowSize(for: config)

            Text(TimeFormatHelper.string(for: config, at: time))
                .font(.system(size: CGFloat(config.fontSize)).monospaced())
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
                .padding(.horizontal, isVertical ? 6 : 12)
                .padding(.vertical, isVertical ? 4 : 12)
                .foregroundColor(currentColor)
                .background(
                    Group {
                        if settings.shareFriendlyWindow {
                            Color.clear
                        } else {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(config.backgroundOpacity))
                        }
                    }
                )
                // Rotate after padding and background so the background follows orientation
                .rotationEffect(.degrees(config.rotation))
                // Constrain the rotated view to the swapped content size so layout uses narrow width
                .frame(width: ideal.width, height: ideal.height)

            // Full-window drag/scroll handle over content so it captures events anywhere
            WindowDragHandle(onCommandScroll: { stepDelta in
                // Hold Command and scroll to adjust size in discrete steps; the clock's
                // window controller resizes the window to match.
                let target = max(12.0, min(400.0, clock.config.fontSize + Double(stepDelta)))
                if abs(target - clock.config.fontSize) > 0.001 {
                    clock.config.fontSize = target
                }
            }, onOptionScroll: { direction in
                // Hold Option and scroll to cycle through colors
                let total = 64
                // Switch to wheel-based palette if currently using named color
                if clock.config.useNamedColor { clock.config.useNamedColor = false }
                let next = (clock.config.namedColorIndex + direction + total) % total
                if next != clock.config.namedColorIndex { clock.config.namedColorIndex = next }
            }, onControlScroll: { deltaY in
                // Hold Control and scroll to adjust background opacity
                let newOpacity = max(0.0, min(1.0, clock.config.backgroundOpacity + Double(deltaY) * 0.01))
                if abs(newOpacity - clock.config.backgroundOpacity) > 0.0001 { clock.config.backgroundOpacity = newOpacity }
            }, onDoubleClick: {
                // Copy the currently displayed text (including any time zone label)
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(TimeFormatHelper.string(for: config, at: time), forType: .string)
            }, onMouseDown: {
                ClockManager.shared.activate(clock)
            }, contextMenu: {
                ClockManager.shared.activate(clock)
                let menu = NSMenu()
                ClockMenus.settingsItems(for: clock).forEach(menu.addItem)
                menu.addItem(.separator())
                menu.addItem(ActionMenuItem("Settings…") { ClockMenus.openSettings() })
                return menu
            })
            .frame(maxWidth: CGFloat.infinity, maxHeight: CGFloat.infinity)
            .ignoresSafeArea()
        }
        .frame(maxWidth: CGFloat.infinity, maxHeight: CGFloat.infinity, alignment: .center)
        .onAppear {
            // Initialize timer according to current precision
            timer = Timer.publish(every: updateInterval, on: .main, in: .common).autoconnect()
        }
        .onChange(of: config.fractionDigits) { _ in
            // Recreate timer when precision changes to reduce CPU usage
            timer.upstream.connect().cancel()
            timer = Timer.publish(every: updateInterval, on: .main, in: .common).autoconnect()
        }
    }

    private var currentColor: Color {
        config.useNamedColor ? Self.namedColor(for: config.namedColorIndex) : Self.color(for: config.namedColorIndex)
    }
}

// MARK: - Window Drag + Command-Scroll Handle

struct WindowDragHandle: NSViewRepresentable {
    typealias NSViewType = DraggingNSView

    var onCommandScroll: (CGFloat) -> Void
    var onOptionScroll: (Int) -> Void
    var onControlScroll: (CGFloat) -> Void
    var onDoubleClick: () -> Void
    var onMouseDown: () -> Void = {}
    var contextMenu: () -> NSMenu? = { nil }

    /// Creates a coordinator that forwards scroll gestures to the SwiftUI callbacks.
    /// - Returns: A configured `Coordinator` instance.
    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator(onCommandScroll: onCommandScroll, onOptionScroll: onOptionScroll, onControlScroll: onControlScroll, onDoubleClick: onDoubleClick)
        coordinator.onMouseDown = onMouseDown
        coordinator.contextMenu = contextMenu
        return coordinator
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
        let c = context.coordinator
        c.onCommandScroll = onCommandScroll
        c.onOptionScroll = onOptionScroll
        c.onControlScroll = onControlScroll
        c.onDoubleClick = onDoubleClick
        c.onMouseDown = onMouseDown
        c.contextMenu = contextMenu
        nsView.coordinator = c
    }

    final class Coordinator {
        var onCommandScroll: (CGFloat) -> Void
        var onOptionScroll: (Int) -> Void
        var onControlScroll: (CGFloat) -> Void
        var onDoubleClick: () -> Void
        var onMouseDown: () -> Void = {}
        var contextMenu: () -> NSMenu? = { nil }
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
            coordinator?.onMouseDown()
            if event.modifierFlags.contains(.control) {
                // Control-click opens the clock's menu, like a right-click.
                showContextMenu(with: event)
                return
            }
            if event.clickCount >= 2 {
                coordinator?.onDoubleClick()
                return
            }
            window?.performDrag(with: event)
        }

        override func rightMouseDown(with event: NSEvent) {
            showContextMenu(with: event)
        }

        private func showContextMenu(with event: NSEvent) {
            guard let menu = coordinator?.contextMenu() else { return }
            NSMenu.popUpContextMenu(menu, with: event, for: self)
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
