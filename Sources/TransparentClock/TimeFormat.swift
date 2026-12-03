import Foundation
import AppKit

enum TimeFormatHelper {
    /// Resolves a stored identifier ("system" or an IANA name) to a time zone.
    static func timeZone(for identifier: String) -> TimeZone {
        if identifier == "system" { return .current }
        return TimeZone(identifier: identifier) ?? .current
    }

    /// The date format for the time itself (without any time zone label).
    static func timeFormat(use12HourClock: Bool, fractionDigits: Int) -> String {
        let frac = max(0, min(2, fractionDigits))
        var fmt = use12HourClock ? "h:mm:ss" : "HH:mm:ss"
        if frac > 0 { fmt += "." + String(repeating: "S", count: frac) }
        if use12HourClock { fmt += " a" }
        return fmt
    }

    // The clock redraws up to 100 times a second; reuse formatters instead of building one per tick.
    private static var formatterCache: [String: DateFormatter] = [:]

    /// A (cached) formatter for a clock's time. Main thread only.
    static func formatter(for config: ClockConfig) -> DateFormatter {
        let fmt = timeFormat(use12HourClock: config.use12HourClock, fractionDigits: config.fractionDigits)
        let tz = config.timeZone
        let key = fmt + "|" + tz.identifier
        if let cached = formatterCache[key] { return cached }
        let df = DateFormatter()
        df.dateFormat = fmt
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = tz
        formatterCache[key] = df
        return df
    }

    /// The text shown after the time for this clock, or nil when the label is off.
    static func zoneLabel(for config: ClockConfig, at date: Date = Date()) -> String? {
        let tz = config.timeZone
        switch config.timeZoneLabelStyle {
        case .none:
            return nil
        case .abbreviation:
            return abbreviation(for: tz, at: date)
        case .offset:
            return offsetLabel(for: tz, at: date)
        case .city:
            return cityName(for: tz, at: date)
        case .name:
            let trimmed = config.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? cityName(for: tz, at: date) : trimmed
        }
    }

    private static var abbreviationFormatters: [String: DateFormatter] = [:]

    /// "PST", "EST", "GMT+1"… in US English, whatever the Mac's own locale.
    /// (`TimeZone.abbreviation()` follows the user's locale and gives "GMT-5" for New York
    /// on many non-US Macs.)
    static func abbreviation(for tz: TimeZone, at date: Date = Date()) -> String {
        let df: DateFormatter
        if let cached = abbreviationFormatters[tz.identifier] {
            df = cached
        } else {
            df = DateFormatter()
            df.locale = Locale(identifier: "en_US")
            df.dateFormat = "zzz"
            df.timeZone = tz
            abbreviationFormatters[tz.identifier] = df
        }
        let s = df.string(from: date)
        return s.isEmpty ? offsetLabel(for: tz, at: date) : s
    }

    /// "UTC", "UTC+1", "UTC-3", "UTC+5:30".
    static func offsetLabel(for tz: TimeZone, at date: Date = Date()) -> String {
        let seconds = tz.secondsFromGMT(for: date)
        if seconds == 0 { return "UTC" }
        let sign = seconds > 0 ? "+" : "-"
        let h = abs(seconds) / 3600
        let m = (abs(seconds) % 3600) / 60
        return m == 0 ? "UTC\(sign)\(h)" : String(format: "UTC%@%d:%02d", sign, h, m)
    }

    /// "Tokyo", "New York", "UTC". Falls back to the UTC offset for zones without a city.
    static func cityName(for tz: TimeZone, at date: Date = Date()) -> String {
        let id = tz.identifier
        if id == "UTC" || id == "GMT" || id.hasPrefix("Etc/") || !id.contains("/") {
            return id == "UTC" || id == "GMT" ? "UTC" : offsetLabel(for: tz, at: date)
        }
        let last = id.split(separator: "/").last.map(String.init) ?? id
        return last.replacingOccurrences(of: "_", with: " ")
    }

    /// The full text a clock shows: the time, plus its time zone label if enabled.
    static func string(for config: ClockConfig, at date: Date = Date()) -> String {
        let time = formatter(for: config).string(from: date)
        guard let label = zoneLabel(for: config, at: date), !label.isEmpty else { return time }
        return time + " " + label
    }

    /// A widest-case string in the clock's format, used to size its window.
    static func sampleString(for config: ClockConfig, at date: Date = Date()) -> String {
        let frac = max(0, min(2, config.fractionDigits))
        var sample = config.use12HourClock ? "12:00:00" : "20:00:00"
        if frac > 0 { sample += "." + String(repeating: "0", count: frac) }
        if config.use12HourClock { sample += " PM" }
        if let label = zoneLabel(for: config, at: date), !label.isEmpty { sample += " " + label }
        return sample
    }

    /// Copies a clock's current time (with its time zone label, if shown) to the clipboard.
    static func copyToClipboard(_ config: ClockConfig) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(string(for: config), forType: .string)
    }
}

/// Time zone choices offered in menus and settings.
enum TimeZoneOptions {
    static let quick: [(name: String, id: String)] = [
        ("UTC (GMT)", "UTC"),
        ("Portland/US", "America/Los_Angeles"),
        ("US/Eastern", "America/New_York"),
        ("London/UK", "Europe/London"),
        ("Europe/Paris", "Europe/Paris"),
        ("Asia/Tokyo", "Asia/Tokyo"),
        ("Australia/Sydney", "Australia/Sydney"),
        ("Australia/Eucla (CWT)", "Australia/Eucla"),
    ]

    /// One representative city per unique GMT offset, sorted by offset.
    static func byOffset(at date: Date = Date()) -> [(name: String, id: String)] {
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
        return byOffset
            .sorted { $0.key < $1.key }
            .map { offset, id in
                let sign = offset >= 0 ? "+" : "-"
                let h = abs(offset) / 3600
                let m = (abs(offset) % 3600) / 60
                return (String(format: "GMT%@%02d:%02d – %@", sign, h, m, id), id)
            }
    }

    static func systemName() -> String { "System (\(TimeZone.current.identifier))" }

    /// True when `id` appears in neither list (so pickers should add it explicitly).
    static func isListed(_ id: String) -> Bool {
        id == "system" || quick.contains { $0.id == id } || byOffset().contains { $0.id == id }
    }
}
