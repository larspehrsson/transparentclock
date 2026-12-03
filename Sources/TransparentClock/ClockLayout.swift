import AppKit

/// Window sizing for a clock. Mirrors the padding ContentView applies around the text.
enum ClockLayout {
    static func isVertical(_ rotation: Double) -> Bool { rotation == 90 || rotation == 270 }

    /// Computes a window content size large enough to render the clock's text plus padding.
    /// - Parameters:
    ///   - config: The clock (format, label, rotation).
    ///   - fontSize: Overrides `config.fontSize` (used when searching for a fitting size).
    static func desiredWindowSize(for config: ClockConfig, fontSize: Double? = nil) -> NSSize {
        let b = breakdown(for: config, fontSize: fontSize ?? config.fontSize)
        if b.vertical {
            // Swap dimensions for 90/270 degrees: visual width becomes unrotated height.
            return NSSize(width: ceil(b.paddedHeight), height: ceil(b.paddedWidth))
        }
        return NSSize(width: ceil(b.paddedWidth), height: ceil(b.paddedHeight))
    }

    /// The largest font size whose window fits within `contentSize`.
    static func fontSize(fitting contentSize: NSSize, config: ClockConfig) -> Double {
        let safe = NSSize(width: max(0, contentSize.width - 2.0), height: max(0, contentSize.height - 2.0))
        func search(_ fits: (NSSize) -> Bool) -> Double {
            var low = 12.0, high = 400.0
            for _ in 0..<18 {
                let mid = (low + high) / 2.0
                if fits(desiredWindowSize(for: config, fontSize: mid)) { low = mid } else { high = mid }
            }
            return low
        }
        let byWidth = search { $0.width <= safe.width }
        let byHeight = search { $0.height <= safe.height }
        return (min(byWidth, byHeight) * 10.0).rounded() / 10.0
    }

    /// Size breakdown copied to the clipboard by "Fit Window to Content" (debug aid).
    static func debugDescription(for config: ClockConfig, finalSize: NSSize, actualContentSize: NSSize?) -> String {
        let b = breakdown(for: config, fontSize: config.fontSize)
        var body = "rotation=\(Int(config.rotation))\n" +
            "sample: \(b.sample)\n" +
            String(format: "measured: %.1fw × %.1fh\n", b.measured.width, b.measured.height) +
            "padding: h=\(Int(b.hPad * 2)) v=\(Int(b.vPad * 2)) extras: w=\(Int(b.extraW)) h=\(Int(b.extraH))\n" +
            String(format: "padded: %.1fw × %.1fh (swapped=%@)\n", b.paddedWidth, b.paddedHeight, b.vertical ? "yes" : "no") +
            String(format: "final: %.0f × %.0f", finalSize.width, finalSize.height)
        if let actual = actualContentSize {
            body += String(format: "\nactual content: %.0f × %.0f", actual.width, actual.height)
        }
        return body
    }

    private struct Breakdown {
        var sample: String
        var measured: NSSize
        var vertical: Bool
        var hPad: CGFloat, vPad: CGFloat, extraW: CGFloat, extraH: CGFloat
        var paddedWidth: CGFloat { measured.width + hPad * 2 + extraW }
        var paddedHeight: CGFloat { measured.height + vPad * 2 + extraH }
    }

    private static func breakdown(for config: ClockConfig, fontSize: Double) -> Breakdown {
        let font = measurementFont(ofSize: fontSize)
        let sample = TimeFormatHelper.sampleString(for: config)
        let measured = (sample as NSString).size(withAttributes: [.font: font])
        let vertical = isVertical(config.rotation)
        // Smaller pre-rotation vertical padding when rotated keeps the vertical bar slim;
        // the extras absorb layout rounding and font metric variance.
        return Breakdown(
            sample: sample,
            measured: measured,
            vertical: vertical,
            hPad: vertical ? 6 : 12,
            vPad: vertical ? 4 : 12,
            extraW: 14,
            extraH: vertical ? 4 : 6
        )
    }

    /// Matches SwiftUI's `.system(size:).monospaced()`, falling back to a fixed-pitch font.
    private static func measurementFont(ofSize size: Double) -> NSFont {
        let target = CGFloat(size.isFinite ? max(6.0, min(400.0, size)) : 60.0)
        let base = NSFont.systemFont(ofSize: target, weight: .regular)
        if let descriptor = base.fontDescriptor.withDesign(.monospaced),
           let mono = NSFont(descriptor: descriptor, size: target) {
            return mono
        }
        return NSFont.userFixedPitchFont(ofSize: target) ?? base
    }

    /// Sets the content size while keeping the window's origin, to avoid drift near screen edges.
    static func setContentSizePreservingOrigin(_ window: NSWindow, _ contentSize: NSSize) {
        var frame = window.frame
        let current = window.contentLayoutRect.size
        frame.size.width += contentSize.width - current.width
        frame.size.height += contentSize.height - current.height
        window.setFrame(frame, display: true)
    }
}
