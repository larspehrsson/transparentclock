import SwiftUI

/// Settings → Clocks: add, remove and configure each clock.
struct ClocksSettingsView: View {
    @ObservedObject var manager: ClockManager
    @State private var selection: UUID?

    private var selectedClock: Clock? {
        let id = selection ?? manager.activeClockID
        return manager.clocks.first { $0.id == id } ?? manager.clocks.first
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                List(selection: Binding(
                    get: { selectedClock?.id },
                    set: { selection = $0 }
                )) {
                    ForEach(manager.clocks) { clock in
                        ClockRow(clock: clock).tag(clock.id)
                    }
                }
                .frame(width: 170)

                HStack(spacing: 4) {
                    Button {
                        selection = manager.addClock(basedOn: selectedClock).id
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("Add a clock with the selected clock's settings")
                    Button {
                        if let clock = selectedClock {
                            manager.close(clock)
                            selection = nil
                        }
                    } label: {
                        Image(systemName: "minus")
                    }
                    .help("Delete the selected clock (uncheck it instead to keep its settings)")
                    .disabled(!manager.canClose)
                }
            }

            if let clock = selectedClock {
                ClockEditor(clock: clock)
            }
        }
    }
}

/// A clock in the list, with a checkbox to enable or disable it.
private struct ClockRow: View {
    @ObservedObject var clock: Clock

    var body: some View {
        HStack(spacing: 6) {
            Toggle("", isOn: $clock.config.isEnabled)
                .labelsHidden()
                .help(clock.config.isEnabled ? "Disable this clock (keeps its settings)" : "Enable this clock")
            VStack(alignment: .leading, spacing: 2) {
                Text(clock.config.displayName)
                Text(clock.config.isEnabled ? TimeFormatHelper.string(for: clock.config) : "Disabled")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(clock.config.isEnabled ? 1 : 0.6)
    }
}

/// The settings of one clock.
private struct ClockEditor: View {
    @ObservedObject var clock: Clock
    @ObservedObject private var settings = SettingsManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            form

            HStack(alignment: .firstTextBaseline) {
                Text("Preview:")
                Text(TimeFormatHelper.string(for: clock.config))
                    .font(.body.monospaced())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.top, 4)

            // Outside the Form, and allowed to wrap, so it isn't cut off at the pane's edge.
            Text("Right-click a clock for its color, size, rotation and more.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var form: some View {
        Form {
            Toggle("Enabled", isOn: $clock.config.isEnabled)
            TextField("Name:", text: $clock.config.name, prompt: Text(TimeFormatHelper.cityName(for: clock.config.timeZone)))
            Picker("Time zone:", selection: $clock.config.timeZoneIdentifier) {
                TimeZonePickerOptions(current: clock.config.timeZoneIdentifier)
            }
            Picker("Show time zone:", selection: $clock.config.timeZoneLabelStyle) {
                ForEach(TimeZoneLabelStyle.allCases) { style in
                    Text(labelTitle(style)).tag(style)
                }
            }
            Picker("Fractional seconds:", selection: $clock.config.fractionDigits) {
                Text("None").tag(0)
                Text(".1").tag(1)
                Text(".2").tag(2)
            }
            Toggle("12-hour clock (am/pm)", isOn: $clock.config.use12HourClock)
            Toggle("Always on top", isOn: $clock.config.isAlwaysOnTop)
                .disabled(settings.shareFriendlyWindow)
        }
    }

    private func labelTitle(_ style: TimeZoneLabelStyle) -> String {
        guard style != .none else { return style.title }
        var preview = clock.config
        preview.timeZoneLabelStyle = style
        guard let example = TimeFormatHelper.zoneLabel(for: preview) else { return style.title }
        return "\(style.title) (\(example))"
    }
}
