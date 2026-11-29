import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject var settings: SettingsManager

    var body: some View {
        Form {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(
                    "Pause on mouse click (global)", isOn: $settings.pauseOnGlobalClickEnabled)
    
                Text("Pause duration")
                    .font(.subheadline)

                HStack(spacing: 6) {
                    TextField(
                        "Milliseconds",
                        value: Binding(
                            get: { pauseDurationMs },
                            set: { updatePauseDuration(ms: $0) }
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
                        get: { Double(pauseDurationMs) },
                        set: { updatePauseDuration(ms: Int($0.rounded())) }
                    ),
                    in: 0...2000,
                    step: 10
                )
                .frame(maxWidth: 220)
                .padding(.top, 6)
                .padding(.bottom, 14)

                Text("Stops updates briefly so clicks don’t capture motion blur.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.pauseOnGlobalClickEnabled)
        }
    }

    private var pauseDurationMs: Int {
        Int(round(settings.pauseOnGlobalClickDuration * 1000))
    }

    private func updatePauseDuration(ms value: Int) {
        let clamped = min(max(value, 0), 2000)
        settings.pauseOnGlobalClickDuration = Double(clamped) / 1000.0
    }
}
