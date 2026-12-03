import Foundation
import Combine

/// How (and whether) a clock shows its time zone after the time.
enum TimeZoneLabelStyle: String, Codable, CaseIterable, Identifiable {
    case none
    case abbreviation
    case offset
    case city
    case name

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Off"
        case .abbreviation: return "Abbreviation"
        case .offset: return "UTC Offset"
        case .city: return "City"
        case .name: return "Clock Name"
        }
    }
}

/// Everything that can differ between two clocks. Persisted as JSON in UserDefaults.
struct ClockConfig: Codable, Equatable {
    var id = UUID()
    /// A user-chosen name, shown in menus and window titles, and after the time when
    /// `timeZoneLabelStyle == .name`.
    var name = ""
    /// A time zone identifier, or "system" to follow the Mac's time zone.
    var timeZoneIdentifier = "system"
    var timeZoneLabelStyle: TimeZoneLabelStyle = .none
    var use12HourClock = false
    var fractionDigits = 0
    var fontSize = 60.0
    var useNamedColor = false
    var namedColorIndex = 0
    var backgroundOpacity = 0.25
    var rotation = 0.0
    var isAlwaysOnTop = false
    /// A disabled clock keeps its settings but has no window.
    var isEnabled = true
    /// Saved window origin (overlay mode); nil places the window automatically.
    var originX: Double?
    var originY: Double?

    init() {}

    // Decode field by field so configs saved by older versions (missing newer keys) still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ClockConfig()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? d.name
        timeZoneIdentifier = try c.decodeIfPresent(String.self, forKey: .timeZoneIdentifier) ?? d.timeZoneIdentifier
        timeZoneLabelStyle = (try? c.decodeIfPresent(TimeZoneLabelStyle.self, forKey: .timeZoneLabelStyle)) ?? d.timeZoneLabelStyle
        use12HourClock = try c.decodeIfPresent(Bool.self, forKey: .use12HourClock) ?? d.use12HourClock
        fractionDigits = try c.decodeIfPresent(Int.self, forKey: .fractionDigits) ?? d.fractionDigits
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? d.fontSize
        useNamedColor = try c.decodeIfPresent(Bool.self, forKey: .useNamedColor) ?? d.useNamedColor
        namedColorIndex = try c.decodeIfPresent(Int.self, forKey: .namedColorIndex) ?? d.namedColorIndex
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? d.backgroundOpacity
        rotation = try c.decodeIfPresent(Double.self, forKey: .rotation) ?? d.rotation
        isAlwaysOnTop = try c.decodeIfPresent(Bool.self, forKey: .isAlwaysOnTop) ?? d.isAlwaysOnTop
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled
        originX = try c.decodeIfPresent(Double.self, forKey: .originX)
        originY = try c.decodeIfPresent(Double.self, forKey: .originY)
    }

    var timeZone: TimeZone { TimeFormatHelper.timeZone(for: timeZoneIdentifier) }

    /// A short human name for the clock: its own name, else its city, else "Local".
    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if timeZoneIdentifier == "system" { return "Local (\(TimeFormatHelper.cityName(for: .current)))" }
        return TimeFormatHelper.cityName(for: timeZone)
    }
}

/// One clock on screen. Views observe it; `ClockManager` persists it and its window follows it.
final class Clock: ObservableObject, Identifiable {
    let id: UUID
    @Published var config: ClockConfig {
        didSet {
            if config != oldValue { onChange?(oldValue) }
        }
    }
    /// Called after `config` changes, with the previous value.
    var onChange: ((ClockConfig) -> Void)?

    init(config: ClockConfig) {
        self.id = config.id
        self.config = config
    }

    // MARK: Actions shared by menus

    func increaseSize() { config.fontSize = min(config.fontSize + 2.0, 400.0) }
    func decreaseSize() { config.fontSize = max(config.fontSize - 2.0, 12.0) }
    func resetSize() { config.fontSize = 60.0 }

    func rotate() {
        let rotations = [0.0, 90.0, 180.0, 270.0]
        let index = rotations.firstIndex(of: config.rotation) ?? 0
        config.rotation = rotations[(index + 1) % rotations.count]
    }

    func copyCurrentTime() { TimeFormatHelper.copyToClipboard(config) }
}
