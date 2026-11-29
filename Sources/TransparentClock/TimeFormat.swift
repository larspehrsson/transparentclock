import Foundation
import AppKit

enum TimeFormatHelper {
    /// Builds a DateFormatter based on provided preferences.
    static func makeFormatter(use12HourClock: Bool, fractionDigits: Int, timeZoneIdentifier: String) -> DateFormatter {
        let df = DateFormatter()
        let frac = max(0, min(2, fractionDigits))
        var fmt = use12HourClock ? "h:mm:ss" : "HH:mm:ss"
        if frac > 0 { fmt += "." + String(repeating: "S", count: frac) }
        if use12HourClock { fmt += " a" }
        df.dateFormat = fmt
        df.locale = Locale(identifier: "en_US_POSIX")
        if timeZoneIdentifier == "system" {
            df.timeZone = .current
        } else {
            df.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        }
        return df
    }

    /// Returns the current time string using the provided format and time zone.
    static func currentTimeString(use12HourClock: Bool, fractionDigits: Int, timeZoneIdentifier: String) -> String {
        let df = makeFormatter(use12HourClock: use12HourClock, fractionDigits: fractionDigits, timeZoneIdentifier: timeZoneIdentifier)
        return df.string(from: Date())
    }

    /// Copies the formatted current time to the clipboard.
    static func copyToClipboard(use12HourClock: Bool, fractionDigits: Int, timeZoneIdentifier: String) {
        let s = currentTimeString(use12HourClock: use12HourClock, fractionDigits: fractionDigits, timeZoneIdentifier: timeZoneIdentifier)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(s, forType: .string)
    }
}