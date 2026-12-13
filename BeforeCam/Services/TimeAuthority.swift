import Foundation

/// Where a capture's timestamp can be trusted from.
enum TimeSource: String, Codable {
    /// The device clock agreed with a network time check made in this boot session.
    case network
    /// No usable network check: the time is the device clock alone (for example when offline).
    case device
}

/// What the clock checks say at one moment.
struct ClockReading: Equatable {
    var source: TimeSource
    /// Device clock minus network time, in seconds, at the last network check. Nil when never checked.
    var offsetSeconds: Double?
    /// True once the wall clock has run backwards against the monotonic uptime counter in this session.
    var rollbackDetected: Bool

    static let offline = ClockReading(source: .device, offsetSeconds: nil, rollbackDetected: false)
}

/// Clock sanity rules. Pure value logic with no I/O, so it is unit tested.
///
/// Two independent checks:
/// 1. Rollback: the wall clock and `ProcessInfo.systemUptime` are sampled together. Uptime only moves
///    forward (it pauses while the device sleeps), so the wall clock can never advance LESS than uptime.
///    If it does, someone set the clock back mid-session.
/// 2. Network: one HTTP `Date` header is compared with the device clock. While that check is fresh,
///    time is projected forward with uptime and the device clock must stay within a tolerance of it.
struct ClockSanity: Equatable {
    struct Sample: Equatable {
        var wall: Date
        var uptime: Double
    }

    struct NetworkSync: Equatable {
        var networkTime: Date
        var deviceTime: Date
        var uptime: Double
    }

    /// How far the device clock may sit from network time and still count as verified.
    static let tolerance: TimeInterval = 120
    /// Slack for the rollback check (timer granularity, leap smear).
    static let rollbackSlack: TimeInterval = 5
    /// A network check older than this (in uptime) no longer vouches for the clock.
    static let syncLifetime: TimeInterval = 30 * 60
    /// Refresh the network check when it is older than this.
    static let refreshAfter: TimeInterval = 10 * 60

    private(set) var anchor: Sample?
    private(set) var rollbackSeen = false
    var sync: NetworkSync?

    /// Starts a new capture session (one walkthrough).
    mutating func beginSession(now: Date, uptime: Double) {
        anchor = Sample(wall: now, uptime: uptime)
        rollbackSeen = false
    }

    func needsRefresh(uptime: Double) -> Bool {
        guard let sync else { return true }
        let age = uptime - sync.uptime
        return age < 0 || age > Self.refreshAfter
    }

    /// Evaluates the clock at a shutter press.
    mutating func reading(now: Date, uptime: Double) -> ClockReading {
        if let current = anchor, uptime >= current.uptime {
            let wallDelta = now.timeIntervalSince(current.wall)
            let uptimeDelta = uptime - current.uptime
            if wallDelta < uptimeDelta - Self.rollbackSlack {
                rollbackSeen = true
            }
        } else {
            // First reading, or the device rebooted: start a fresh anchor.
            anchor = Sample(wall: now, uptime: uptime)
        }

        var source = TimeSource.device
        var offset: Double?
        if let sync {
            offset = sync.deviceTime.timeIntervalSince(sync.networkTime)
            let age = uptime - sync.uptime
            if age >= 0, age <= Self.syncLifetime {
                let expected = sync.networkTime.addingTimeInterval(age)
                if abs(now.timeIntervalSince(expected)) <= Self.tolerance {
                    source = .network
                }
            }
        }
        if rollbackSeen { source = .device }
        return ClockReading(source: source, offsetSeconds: offset, rollbackDetected: rollbackSeen)
    }

    /// Parses an HTTP `Date` header (RFC 7231 IMF-fixdate), for example "Sun, 13 Dec 2026 10:51:29 GMT".
    static func parseHTTPDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: value.trimmingCharacters(in: .whitespaces))
    }
}

/// Runs the passive network time check and keeps the session's clock state.
///
/// The only network traffic the app ever makes: one `HEAD` request to an Apple test page, reading
/// the `Date` response header. Nothing about the user, the stay or the photo is sent, no account or
/// server of ours is involved, and when the device is offline captures are simply tagged
/// "Device Time (Offline)".
@MainActor
final class TimeAuthority {
    static let shared = TimeAuthority()

    private static let endpoint = URL(string: "https://www.apple.com/library/test/success.html")
    private var sanity = ClockSanity()
    private var refreshing = false

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 8
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        return URLSession(configuration: configuration)
    }()

    private init() {}

    /// Call when the camera opens: anchors the rollback check and refreshes the network check.
    func beginSession() {
        sanity.beginSession(now: Date(), uptime: ProcessInfo.processInfo.systemUptime)
        refreshIfNeeded()
    }

    /// The clock verdict for a capture taken right now.
    func reading(now: Date = Date(), uptime: Double = ProcessInfo.processInfo.systemUptime) -> ClockReading {
        let result = sanity.reading(now: now, uptime: uptime)
        refreshIfNeeded()
        return result
    }

    func refreshIfNeeded() {
        guard !refreshing, sanity.needsRefresh(uptime: ProcessInfo.processInfo.systemUptime) else { return }
        refreshing = true
        Task { [weak self] in
            await self?.refresh()
            self?.refreshing = false
        }
    }

    private func refresh() async {
        guard let url = Self.endpoint else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        let started = ProcessInfo.processInfo.systemUptime
        guard let (_, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              let header = http.value(forHTTPHeaderField: "Date"),
              let serverDate = ClockSanity.parseHTTPDate(header) else {
            return
        }
        let finished = ProcessInfo.processInfo.systemUptime
        let roundTrip = finished - started
        // A slow answer says little about the present moment; skip it and try again later.
        guard roundTrip >= 0, roundTrip < 5 else { return }
        sanity.sync = ClockSanity.NetworkSync(
            networkTime: serverDate.addingTimeInterval(roundTrip / 2),
            deviceTime: Date(),
            uptime: finished
        )
    }
}
