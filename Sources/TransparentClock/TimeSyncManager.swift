import Foundation
import UserNotifications

final class TimeSyncManager: ObservableObject {
    static let shared = TimeSyncManager()

    @Published var hourlyCheckEnabled: Bool = true {
        didSet { configureTimer() }
    }
    var serverHost: String = ""
    var thresholdSeconds: Double = 0.5 {
        didSet {
            if !thresholdSeconds.isFinite || thresholdSeconds < 0.0 {
                thresholdSeconds = 0.5
            }
        }
    }

    private var timer: Timer?
    private let ntp = NTPClient()

    // Last check info for UI display
    @Published var lastCheckedAt: Date?
    @Published var lastOffsetMs: Int?
    @Published var lastAheadBehind: String?
    @Published var lastServerHost: String?
    @Published var lastServerAddress: String?

    /// Creates a `TimeSyncManager` and primes notifications and the hourly timer.
    init() {
        requestNotificationPermission()
        configureTimer()
    }

    /// Requests user authorization for alert and sound notifications.
    func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Queries the configured NTP server and posts a notification depending on results.
    /// - Parameter alwaysNotify: If `true`, always post a result notification; otherwise only when out-of-sync.
    func checkNow(alwaysNotify: Bool = false) {
        ntp.query(host: serverHost) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let res):
                let delta = res.offsetSeconds
                let ms = Int(round(abs(delta) * 1000))
                let aheadBehind = delta > 0 ? "ahead" : (delta < 0 ? "behind" : "exact")
                DispatchQueue.main.async {
                    self.lastCheckedAt = Date()
                    // Persist timestamp for menu display in status bar
                    UserDefaults.standard.set(self.lastCheckedAt!.timeIntervalSince1970, forKey: "lastTimeCheckTimestamp")
                    self.lastOffsetMs = ms
                    self.lastAheadBehind = aheadBehind
                    self.lastServerHost = res.serverHost
                    self.lastServerAddress = res.serverAddress
                }
                if alwaysNotify {
                    self.postResultNotification(offset: delta, host: res.serverHost, address: res.serverAddress)
                } else if abs(delta) > self.thresholdSeconds {
                    self.postResultNotification(offset: delta, host: res.serverHost, address: res.serverAddress)
                }
            case .failure:
                break
            }
        }
    }

    /// Starts or stops the hourly check timer based on `hourlyCheckEnabled`.
    private func configureTimer() {
        timer?.invalidate()
        guard hourlyCheckEnabled else { return }
        DispatchQueue.main.async {
            self.timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
                self?.checkNow(alwaysNotify: false)
            }
        }
    }

    /// Posts a user notification summarizing the last sync result.
    /// - Parameters:
    ///   - offset: Signed seconds offset; positive means system clock is ahead.
    ///   - host: The NTP server hostname.
    ///   - address: The resolved server address if available.
    private func postResultNotification(offset: Double, host: String, address: String?) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        let ms = Int(round(abs(offset) * 1000))
        let aheadBehind = offset > 0 ? "ahead" : (offset < 0 ? "behind" : "exact")
        content.title = "Time sync result"
        if aheadBehind == "exact" {
            if let addr = address {
                content.body = "System clock matches \(host) [\(addr)]."
            } else {
                content.body = "System clock matches \(host)."
            }
        } else {
            if let addr = address {
                content.body = "System clock is \(ms) ms \(aheadBehind) vs \(host) [\(addr)]."
            } else {
                content.body = "System clock is \(ms) ms \(aheadBehind) vs \(host)."
            }
        }
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }
 
}
