import Foundation
import Network

struct NTPResult {
    let offsetSeconds: Double // positive means system clock is ahead of server
    let roundTripDelay: Double
    let serverHost: String
    let serverAddress: String?
}

final class NTPClient {
    private static let ntpEpochDelta: TimeInterval = 2208988800 // seconds between 1900 and 1970

    /// Converts a `Date` to NTP 64-bit timestamp components (seconds, fractional) in big-endian.
    /// - Parameter date: The wall-clock date to convert.
    /// - Returns: Tuple of big-endian 32-bit seconds and fractional seconds.
    private static func ntpTimestampComponents(for date: Date) -> (UInt32, UInt32) {
        let secondsSince1900 = date.timeIntervalSince1970 + ntpEpochDelta
        let seconds = floor(secondsSince1900)
        let fractional = secondsSince1900 - seconds
        let sec = UInt32(seconds)
        let frac = UInt32(fractional * Double(UInt32.max) + 0.5)
        return (sec.bigEndian, frac.bigEndian)
    }

    /// Reads an NTP timestamp from raw packet data and converts it to seconds since 1900.
    /// - Parameters:
    ///   - data: The packet data containing the 64-bit timestamp.
    ///   - offset: Byte offset where the 64-bit timestamp begins.
    /// - Returns: Seconds since 1900 as a `Double`, or 0 if out of range.
    private static func ntpTimestampToSeconds(_ data: Data, at offset: Int) -> Double {
        guard data.count >= offset + 8 else { return 0 }
        let secBE = data.withUnsafeBytes { $0.load(fromByteOffset: offset, as: UInt32.self) }
        let fracBE = data.withUnsafeBytes { $0.load(fromByteOffset: offset + 4, as: UInt32.self) }
        let sec = TimeInterval(UInt32(bigEndian: secBE))
        let frac = TimeInterval(UInt32(bigEndian: fracBE)) / TimeInterval(UInt32.max)
        return sec + frac
    }

    /// Performs an NTP query over UDP and computes the clock offset and delay.
    /// The request is re-sent at intervals until a reply arrives, since a single UDP packet is easily lost.
    /// - Parameters:
    ///   - host: NTP server hostname.
    ///   - timeout: Time to wait before giving up on the query.
    ///   - attempts: Number of requests sent, spread evenly across the timeout.
    ///   - completion: Called exactly once with the result, or an error on failure or timeout.
    func query(host: String, timeout: TimeInterval = 3.0, attempts: Int = 3, completion: @escaping (Result<NTPResult, Error>) -> Void) {
        let params = NWParameters.udp
        let connection = NWConnection(host: NWEndpoint.Host(host), port: 123, using: params)
        let queue = DispatchQueue(label: "ntp.client.queue")

        // Transmit timestamp of each request sent (raw 8 bytes) -> local send time (t1).
        // The server echoes it back as the Originate Timestamp, which tells us which request a reply answers.
        var sentRequests: [Data: Double] = [:]

        // Ensures the caller hears back exactly once, including on timeout. Only touched on `queue`.
        var finished = false
        let finish: (Result<NTPResult, Error>) -> Void = { result in
            guard !finished else { return }
            finished = true
            completion(result)
            connection.cancel()
        }

        func sendRequest() {
            guard !finished else { return }
            // Build NTP request (48 bytes)
            var packet = Data(count: 48)
            // LI=0, VN=4, Mode=3 (client)
            packet[0] = 0x23
            let now = Date()
            let (secBE, fracBE) = Self.ntpTimestampComponents(for: now)
            // Set Transmit Timestamp at bytes 40..47
            withUnsafeBytes(of: secBE) { packet.replaceSubrange(40..<44, with: $0) }
            withUnsafeBytes(of: fracBE) { packet.replaceSubrange(44..<48, with: $0) }
            sentRequests[packet.subdata(in: 40..<48)] = now.timeIntervalSince1970 + Self.ntpEpochDelta

            connection.send(content: packet, completion: .contentProcessed { sendError in
                if let error = sendError {
                    finish(.failure(error))
                }
            })
        }

        func receiveReply() {
            guard !finished else { return }
            connection.receive(minimumIncompleteLength: 48, maximumLength: 512) { data, _, _, receiveError in
                if let error = receiveError {
                    finish(.failure(error))
                    return
                }
                let t4 = Date().timeIntervalSince1970 + Self.ntpEpochDelta
                guard let data = data.map({ Data($0) }), data.count >= 48,
                      let t1 = sentRequests[data.subdata(in: 24..<32)] else {
                    // Malformed or not an answer to one of our requests; keep waiting.
                    receiveReply()
                    return
                }

                // Stratum 0 is a "kiss-o'-death": the server declined to answer (e.g. rate limiting).
                if data[1] == 0 {
                    let code = String(decoding: data.subdata(in: 12..<16), as: UTF8.self)
                    finish(.failure(NSError(domain: "NTP", code: -3, userInfo: [NSLocalizedDescriptionKey: "Server declined the request (\(code))"])))
                    return
                }

                let t2 = Self.ntpTimestampToSeconds(data, at: 32)
                let t3 = Self.ntpTimestampToSeconds(data, at: 40)

                // offset = ((t2 - t1) + (t3 - t4)) / 2
                let offset = ((t2 - t1) + (t3 - t4)) / 2.0
                let delay = (t4 - t1) - (t3 - t2)

                // Attempt to capture the resolved remote endpoint address (e.g., IP:port)
                var addressString: String?
                if let ep = connection.currentPath?.remoteEndpoint {
                    switch ep {
                    case .hostPort(let host, let port):
                        addressString = "\(host):\(port)"
                    default:
                        addressString = ep.debugDescription
                    }
                }

                finish(.success(NTPResult(offsetSeconds: offset,
                                          roundTripDelay: delay,
                                          serverHost: host,
                                          serverAddress: addressString)))
            }
        }

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                receiveReply()
                sendRequest()
                // Re-send if no reply has arrived yet; any reply to any request completes the query.
                let interval = timeout / Double(max(attempts, 1))
                for n in 1..<max(attempts, 1) {
                    queue.asyncAfter(deadline: .now() + interval * Double(n)) { sendRequest() }
                }
            case .failed(let error):
                finish(.failure(error))
            default:
                break
            }
        }

        connection.start(queue: queue)

        // Timeout
        queue.asyncAfter(deadline: .now() + timeout) {
            finish(.failure(NSError(domain: "NTP", code: -2, userInfo: [NSLocalizedDescriptionKey: "Timed out"])))
        }
    }
}
