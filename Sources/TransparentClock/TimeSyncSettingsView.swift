import SwiftUI

struct TimeSyncSettingsView: View {
    @ObservedObject var settings: SettingsManager

    var body: some View {
        Form {
            VStack(alignment: .leading, spacing: 12) {
                Text("Drift threshold")
                    .font(.subheadline)

                HStack(spacing: 6) {
                    TextField(
                        "Milliseconds",
                        value: Binding(
                            get: { thresholdMs },
                            set: { updateThreshold(ms: $0) }
                        ),
                        format: .number
                    )
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 90, idealWidth: 110, maxWidth: 140)
                    .multilineTextAlignment(.trailing)
                    .layoutPriority(1)

                    Text("ms")
                        .foregroundStyle(.secondary)
                }

                Slider(
                    value: Binding(
                        get: { Double(thresholdMs) },
                        set: { updateThreshold(ms: Int($0.rounded())) }
                    ),
                    in: 0...500,
                    step: 1
                )
                .frame(maxWidth: 220)
                .padding(.top, 6)
                .padding(.bottom, 14)

                Text("Alerts trigger only when the measured drift exceeds this amount.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var thresholdMs: Int {
        Int(round(settings.ntpThresholdSeconds * 1000))
    }

    private func updateThreshold(ms value: Int) {
        let clamped = min(max(value, 0), 500)
        settings.ntpThresholdSeconds = Double(clamped) / 1000.0
    }
}
