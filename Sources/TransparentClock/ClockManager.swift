import AppKit
import Combine

/// The list of clocks: persistence, their windows, and which one menu commands act on.
final class ClockManager: ObservableObject {
    static let shared = ClockManager()

    private static let storageKey = "clocks"

    @Published private(set) var clocks: [Clock] = []
    /// The clock menu commands act on: the one last clicked or focused.
    @Published private(set) var activeClockID: UUID

    private var controllers: [UUID: ClockWindowController] = [:]
    private var windowsShown = false

    var activeClock: Clock {
        clocks.first { $0.id == activeClockID } ?? clocks[0]
    }

    private init() {
        var configs = Self.loadConfigs()
        if configs.isEmpty { configs = [Self.migrateLegacyConfig()] }
        let loaded = configs.map(Clock.init(config:))
        activeClockID = loaded[0].id
        clocks = loaded
        loaded.forEach(wire)
        save()
    }

    // MARK: Persistence

    private static func loadConfigs() -> [ClockConfig] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let configs = try? JSONDecoder().decode([ClockConfig].self, from: data) else { return [] }
        return configs
    }

    /// Builds the first clock from the single-clock settings older versions stored.
    private static func migrateLegacyConfig() -> ClockConfig {
        let d = UserDefaults.standard
        var c = ClockConfig()
        c.use12HourClock = d.bool(forKey: "use12HourClock")
        c.fractionDigits = d.integer(forKey: "fractionDigits")
        c.timeZoneIdentifier = d.string(forKey: "timeZoneIdentifier") ?? "system"
        c.isAlwaysOnTop = d.bool(forKey: "isAlwaysOnTop")
        let size = d.double(forKey: "fontSize")
        c.fontSize = size >= 12 && size <= 400 ? size : 60.0
        c.useNamedColor = d.bool(forKey: "useNamedColor")
        c.namedColorIndex = d.integer(forKey: "namedColorIndex")
        c.backgroundOpacity = d.object(forKey: "backgroundOpacity") as? Double ?? 0.25
        c.rotation = d.double(forKey: "rotation")
        if d.bool(forKey: "windowOriginSaved"),
           let x = d.object(forKey: "windowOriginX") as? Double, x.isFinite,
           let y = d.object(forKey: "windowOriginY") as? Double, y.isFinite {
            c.originX = x
            c.originY = y
        }
        return c
    }

    private func save() {
        if let data = try? JSONEncoder().encode(clocks.map(\.config)) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private func wire(_ clock: Clock) {
        clock.onChange = { [weak self, weak clock] old in
            guard let self = self, let clock = clock else { return }
            self.objectWillChange.send()
            self.save()
            self.controllers[clock.id]?.configChanged(from: old)
            if old.isEnabled != clock.config.isEnabled { self.enabledChanged(clock) }
        }
    }

    // MARK: Windows

    /// Opens a window for every clock (once, at launch).
    func showWindows() {
        guard !windowsShown else { return }
        windowsShown = true
        for clock in clocks where clock.config.isEnabled && controllers[clock.id] == nil {
            controllers[clock.id] = ClockWindowController(clock: clock, clickPause: .shared)
        }
        if !activeClock.config.isEnabled, let firstEnabled = clocks.first(where: { $0.config.isEnabled }) {
            activeClockID = firstEnabled.id
        }
        orderFrontAll()
    }

    /// Opens or closes a clock's window when it is enabled or disabled. A disabled clock keeps
    /// its settings (including its position) but has no window and no running timer.
    private func enabledChanged(_ clock: Clock) {
        guard windowsShown else { return }
        if clock.config.isEnabled {
            guard controllers[clock.id] == nil else { return }
            let controller = ClockWindowController(clock: clock, clickPause: .shared)
            controllers[clock.id] = controller
            if NSApp.activationPolicy() == .regular {
                controller.window.makeKeyAndOrderFront(nil)
            } else {
                controller.window.orderFrontRegardless()
            }
            activate(clock)
        } else {
            removeWindow(for: clock)
            if activeClockID == clock.id, let other = clocks.first(where: { $0.config.isEnabled }) {
                activeClockID = other.id
            }
        }
    }

    private func removeWindow(for clock: Clock) {
        if let controller = controllers.removeValue(forKey: clock.id) {
            controller.window.delegate = nil
            controller.window.orderOut(nil)
        }
    }

    /// Brings every clock window forward (e.g. after clicking the Dock icon).
    func orderFrontAll() {
        let accessory = NSApp.activationPolicy() != .regular
        for clock in clocks {
            guard let window = controllers[clock.id]?.window else { continue }
            if accessory { window.orderFrontRegardless() } else { window.orderFront(nil) }
        }
        if !accessory { controllers[activeClockID]?.window.makeKeyAndOrderFront(nil) }
    }

    func window(for clock: Clock) -> NSWindow? { controllers[clock.id]?.window }

    func applyStyleToAll() {
        controllers.values.forEach { $0.applyStyle() }
    }

    func center(_ clock: Clock) { controllers[clock.id]?.center() }

    func fitToContent(_ clock: Clock) { controllers[clock.id]?.fitToContent() }

    // MARK: Adding and removing

    func activate(_ clock: Clock) {
        if activeClockID != clock.id { activeClockID = clock.id }
    }

    /// Adds a clock with the same settings as `template` (the active clock by default),
    /// optionally in another time zone, and opens it just below the template.
    @discardableResult
    func addClock(basedOn template: Clock? = nil, timeZoneIdentifier: String? = nil) -> Clock {
        let source = template ?? activeClock
        var config = source.config
        config.id = UUID()
        config.name = ""
        config.originX = nil
        config.originY = nil
        config.isEnabled = true
        if let tz = timeZoneIdentifier { config.timeZoneIdentifier = tz }
        let clock = Clock(config: config)
        wire(clock)
        clocks.append(clock)
        save()
        if windowsShown {
            let controller = ClockWindowController(clock: clock, clickPause: .shared, placeBelow: window(for: source))
            controllers[clock.id] = controller
            if NSApp.activationPolicy() == .regular {
                controller.window.makeKeyAndOrderFront(nil)
            } else {
                controller.window.orderFrontRegardless()
            }
        }
        activate(clock)
        return clock
    }

    var canClose: Bool { clocks.count > 1 }

    /// Deletes a clock and closes its window. The last clock is only disabled (the Dock icon,
    /// menus or Settings bring it back), so there is always one clock to configure.
    func close(_ clock: Clock) {
        guard canClose else {
            clock.config.isEnabled = false
            return
        }
        clocks.removeAll { $0.id == clock.id }
        clock.onChange = nil
        removeWindow(for: clock)
        if activeClockID == clock.id {
            activeClockID = (clocks.first { $0.config.isEnabled } ?? clocks[0]).id
        }
        save()
    }
}
