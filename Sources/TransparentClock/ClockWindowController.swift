import AppKit
import SwiftUI

/// Borderless windows can't become key by default; clocks need to, so menu commands
/// (and Cmd-key shortcuts) act on the clock you last clicked.
final class ClockWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Owns one clock's window and keeps it in step with the clock's settings.
final class ClockWindowController: NSObject, NSWindowDelegate {
    let clock: Clock
    let window: ClockWindow
    private let settings = SettingsManager.shared
    private var isShareMode: Bool?

    init(clock: Clock, clickPause: ClickPauseManager, placeBelow anchor: NSWindow? = nil) {
        self.clock = clock
        let size = ClockLayout.desiredWindowSize(for: clock.config)
        window = ClockWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .canJoinAllSpaces
        window.contentView = NSHostingView(rootView: ContentView(clock: clock, clickPause: clickPause))
        window.delegate = self
        updateTitle()
        applyStyle()
        place(below: anchor)
    }

    // MARK: Placement

    private func place(below anchor: NSWindow?) {
        if let x = clock.config.originX, let y = clock.config.originY,
           isVisibleOnSomeScreen(NSRect(origin: NSPoint(x: x, y: y), size: window.frame.size)) {
            window.setFrameOrigin(NSPoint(x: x, y: y))
            return
        }
        if let anchor = anchor {
            let origin = NSPoint(x: anchor.frame.minX, y: anchor.frame.minY - window.frame.height - 8)
            if isVisibleOnSomeScreen(NSRect(origin: origin, size: window.frame.size)) {
                window.setFrameOrigin(origin)
                return
            }
        }
        center()
    }

    private func isVisibleOnSomeScreen(_ frame: NSRect) -> Bool {
        NSScreen.screens.contains { $0.visibleFrame.intersects(frame) }
    }

    /// Centers the window on its screen and forgets the saved position.
    func center() {
        if let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            var frame = window.frame
            frame.origin.x = visible.midX - frame.width / 2.0
            frame.origin.y = visible.midY - frame.height / 2.0
            window.setFrame(frame, display: true, animate: window.isVisible)
        } else {
            window.center()
        }
        clock.config.originX = nil
        clock.config.originY = nil
    }

    // MARK: Style

    /// Switches between the borderless overlay and the standard (screen-sharing) window.
    func applyStyle() {
        let share = settings.shareFriendlyWindow
        if share {
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.titleVisibility = .visible
            window.titlebarAppearsTransparent = false
            window.hasShadow = true
            window.isOpaque = true
            window.backgroundColor = .windowBackgroundColor
            window.isMovableByWindowBackground = false
            // Normal level so meeting apps list it; "Always on top" is ignored while sharing.
            window.level = .normal
            window.contentMinSize = NSSize(width: 16, height: 16)
            window.minSize = NSSize(width: 100, height: 60)
            if isShareMode != true {
                // Allow any font size that fits; clamp only if too large.
                let maxFit = ClockLayout.fontSize(fitting: window.contentLayoutRect.size, config: clock.config)
                if clock.config.fontSize > maxFit + 0.01 { clock.config.fontSize = maxFit }
            }
        } else {
            window.styleMask = [.borderless]
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.isMovableByWindowBackground = true
            window.titlebarAppearsTransparent = true
            window.level = clock.config.isAlwaysOnTop ? .floating : .normal
            fitToContent()
        }
        isShareMode = share
    }

    func fitToContent() {
        ClockLayout.setContentSizePreservingOrigin(window, ClockLayout.desiredWindowSize(for: clock.config))
    }

    private func updateTitle() {
        let name = clock.config.displayName
        window.title = "Transparent Clock – \(name)"
    }

    /// Reacts to a change in the clock's settings.
    func configChanged(from old: ClockConfig) {
        let new = clock.config
        if old.name != new.name || old.timeZoneIdentifier != new.timeZoneIdentifier { updateTitle() }
        if old.isAlwaysOnTop != new.isAlwaysOnTop && !settings.shareFriendlyWindow {
            window.level = new.isAlwaysOnTop ? .floating : .normal
        }

        let layoutChanged = old.rotation != new.rotation
            || TimeFormatHelper.sampleString(for: old) != TimeFormatHelper.sampleString(for: new)
        if settings.shareFriendlyWindow {
            if layoutChanged {
                // Keep the window size and refit the font to it.
                refitFontToWindow()
            } else if old.fontSize != new.fontSize {
                // Growing past what fits grows the window too.
                let maxFit = ClockLayout.fontSize(fitting: window.contentLayoutRect.size, config: new)
                if new.fontSize > maxFit + 0.01 {
                    window.setContentSize(ClockLayout.desiredWindowSize(for: new))
                }
            }
        } else if layoutChanged || old.fontSize != new.fontSize {
            fitToContent()
        }
    }

    private func refitFontToWindow() {
        let fit = ClockLayout.fontSize(fitting: window.contentLayoutRect.size, config: clock.config)
        if abs(fit - clock.config.fontSize) > 0.01 { clock.config.fontSize = fit }
    }

    // MARK: NSWindowDelegate

    func windowDidMove(_ notification: Notification) {
        // Remember the overlay position across restarts.
        guard !settings.shareFriendlyWindow else { return }
        let origin = window.frame.origin
        if clock.config.originX != Double(origin.x) || clock.config.originY != Double(origin.y) {
            clock.config.originX = Double(origin.x)
            clock.config.originY = Double(origin.y)
        }
    }

    func windowDidResize(_ notification: Notification) {
        // In the standard window, resizing the window scales the font.
        guard settings.shareFriendlyWindow else { return }
        refitFontToWindow()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        ClockManager.shared.activate(clock)
    }

    /// The standard window's close button disables the clock (its settings are kept);
    /// "Delete This Clock" in its menu removes it.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        clock.config.isEnabled = false
        return false
    }
}
