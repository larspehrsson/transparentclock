import SwiftUI

struct ServerSettingsView: View {
    @ObservedObject var settings: SettingsManager
    @State private var newServerHost: String = ""
    @State private var testResults: [String: ServerTestStatus] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("NTP Servers")
                    .font(.headline)
                Spacer()
                Button(action: testAllServers) {
                    Label("Test", systemImage: "antenna.radiowaves.left.and.right")
                }
                .disabled(isTesting || settings.ntpServers.isEmpty)
                .help("Query each server and show its offset from this Mac's clock")
            }

            List {
                ForEach(Array(settings.ntpServers.enumerated()), id: \.offset) { index, server in
                    HStack(spacing: 8) {
                        Text(server)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if server == settings.ntpServerHost {
                            Text("In use")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.15)))
                        }
                        Spacer(minLength: 8)
                        statusView(for: testResults[server])
                        Button {
                            moveServer(at: index, by: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == 0)
                        .help("Move up")
                        Button {
                            moveServer(at: index, by: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == settings.ntpServers.count - 1)
                        .help("Move down")
                        Button {
                            removeServer(at: index)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("Remove this server")
                    }
                    .padding(.vertical, 2)
                }
                .onMove { settings.ntpServers.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))

            HStack {
                TextField("Add server host name", text: $newServerHost)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addServer)
                Button("Add", action: addServer)
                    .disabled(trimmedNewHost.isEmpty)
            }

            Text("Drag or use the arrows to reorder; the order is reflected in the server menu. Offset is how far this Mac's clock is from the server.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func statusView(for status: ServerTestStatus?) -> some View {
        switch status {
        case .none:
            EmptyView()
        case .testing:
            ProgressView()
                .controlSize(.small)
        case .success(let result):
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                Text(Self.describeOffset(result.offsetSeconds))
                    .monospacedDigit()
            }
            .font(.callout)
            .help("Reachable\(result.serverAddress.map { " at \($0)" } ?? "") · round trip \(Self.formatMs(result.roundTripDelay))")
        case .failure(let message):
            HStack(spacing: 4) {
                Image(systemName: "xmark.octagon.fill")
                    .foregroundColor(.red)
                Text("Unreachable")
            }
            .font(.callout)
            .help(message)
        }
    }

    private var isTesting: Bool {
        testResults.values.contains { if case .testing = $0 { return true } else { return false } }
    }

    private var trimmedNewHost: String {
        newServerHost.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func testAllServers() {
        for server in Set(settings.ntpServers) {
            testResults[server] = .testing
            NTPClient().query(host: server) { result in
                DispatchQueue.main.async {
                    switch result {
                    case .success(let res):
                        testResults[server] = .success(res)
                    case .failure(let error):
                        testResults[server] = .failure(error.localizedDescription)
                    }
                }
            }
        }
    }

    /// NTP offset is the correction to apply locally: positive means this Mac is behind the server.
    private static func describeOffset(_ offset: Double) -> String {
        let ms = abs(offset) * 1000
        if ms < 0.5 { return "in sync" }
        return "\(formatMs(abs(offset))) \(offset > 0 ? "behind" : "ahead")"
    }

    private static func formatMs(_ seconds: Double) -> String {
        let ms = seconds * 1000
        return ms >= 1000 ? String(format: "%.2f s", seconds) : String(format: "%.0f ms", ms)
    }

    private func addServer() {
        let host = trimmedNewHost
        guard !host.isEmpty else { return }
        settings.ntpServers.append(host)
        newServerHost = ""
    }

    private func moveServer(at index: Int, by delta: Int) {
        let target = index + delta
        guard settings.ntpServers.indices.contains(target) else { return }
        settings.ntpServers.swapAt(index, target)
    }

    private func removeServer(at index: Int) {
        removeServers(at: IndexSet(integer: index))
    }

    private func removeServers(at offsets: IndexSet) {
        settings.ntpServers.remove(atOffsets: offsets)

        guard !settings.ntpServers.contains(settings.ntpServerHost) else { return }

        if let first = settings.ntpServers.first {
            settings.ntpServerHost = first
        } else {
            let fallbackServer = "time.apple.com"

            // Keep at least one server defined so the picker remains usable.
            settings.ntpServers = [fallbackServer]
            settings.ntpServerHost = fallbackServer
        }
    }
}

private enum ServerTestStatus {
    case testing
    case success(NTPResult)
    case failure(String)
}
