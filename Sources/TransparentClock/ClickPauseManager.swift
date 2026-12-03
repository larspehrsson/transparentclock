import AppKit
import Combine

final class ClickPauseManager: ObservableObject {
    /// Shared by every clock window.
    static let shared = ClickPauseManager()

    @Published var pausedUntil: Date = .distantPast

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var isEnabled: Bool = false
    private var pauseDuration: TimeInterval = 0.25

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            startMonitoring()
        } else {
            stopMonitoring()
        }
    }

    deinit {
        stopMonitoring()
    }

    private func startMonitoring() {
        stopMonitoring()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.handleGlobalClick()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            self?.handleGlobalClick()
            return event
        }
    }

    private func stopMonitoring() {
        if let m = globalMonitor { NSEvent.removeMonitor(m); globalMonitor = nil }
        if let m = localMonitor { NSEvent.removeMonitor(m); localMonitor = nil }
    }

    func setPauseDuration(_ duration: TimeInterval) {
        let clamped = max(0.0, min(2.0, duration))
        pauseDuration = clamped.isFinite ? clamped : 0.25
    }

    private func handleGlobalClick() {
        guard isEnabled else { return }
        // Pause the clock updates for the configured duration
        pausedUntil = Date().addingTimeInterval(pauseDuration)
    }
}
