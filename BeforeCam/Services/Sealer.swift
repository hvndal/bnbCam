import CryptoKit
import Foundation

/// Tamper-evident sealing.
///
/// Each capture gets:
/// - `fileHash`: SHA-256 of the exact bytes written to disk.
/// - `seal`: SHA-256 over the previous seal, the capture's metadata in a fixed text
///   form, and the file hash. Seals form a chain per stay, so removing, editing or
///   reordering any capture breaks every seal after it.
enum Sealer {
    static let genesis = String(repeating: "0", count: 64)

    struct Metadata: Equatable {
        var sequence: Int
        var phase: String
        var kind: String
        var capturedAt: Date
        var systemUptime: Double
        var timeZoneID: String
        var latitude: Double?
        var longitude: Double?
        var altitude: Double?
        var horizontalAccuracy: Double?
        var heading: Double?
        var deviceModel: String
        var systemVersion: String
        var appVersion: String
        var stayID: UUID
        var captureID: UUID
        /// Extra sealed lines for format v2 (original file hash, clock checks, attitude, optics, session).
        /// Nil keeps the v1 form, so every seal made before build 2 still verifies.
        var extras: [String]? = nil
        /// 2 for the original extra lines, 3 when the length of a video is sealed too. Ignored without extras.
        var extrasVersion: Int = 2

        /// Language-neutral, stable text form. Never localized.
        var canonical: String {
            func num(_ value: Double?, _ digits: Int) -> String {
                guard let value else { return "-" }
                return String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
            }
            let base = [
                extras == nil ? "v1" : "v\(extrasVersion)",
                "stay=\(stayID.uuidString)",
                "capture=\(captureID.uuidString)",
                "seq=\(sequence)",
                "phase=\(phase)",
                "kind=\(kind)",
                "time=\(Sealer.iso8601.string(from: capturedAt))",
                "uptime=\(num(systemUptime, 3))",
                "tz=\(timeZoneID)",
                "lat=\(num(latitude, 6))",
                "lon=\(num(longitude, 6))",
                "alt=\(num(altitude, 1))",
                "acc=\(num(horizontalAccuracy, 1))",
                "hdg=\(num(heading, 1))",
                "device=\(deviceModel)",
                "os=\(systemVersion)",
                "app=\(appVersion)",
            ]
            return (base + (extras ?? [])).joined(separator: "\n")
        }
    }

    static let iso8601: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter
    }()

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(fileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func seal(previous: String, metadata: Metadata, fileHash: String) -> String {
        let text = previous + "\n" + metadata.canonical + "\n" + fileHash
        return sha256(Data(text.utf8))
    }
}

/// Result of re-checking one capture or a whole stay.
enum SealCheck: Equatable {
    case valid
    case fileChanged
    case fileMissing
    case chainBroken
    case notSealed
}

extension Sealer {
    static func metadata(for capture: Capture, stayID: UUID) -> Metadata {
        Metadata(sequence: capture.sequence,
                 phase: capture.phaseRaw,
                 kind: capture.kindRaw,
                 capturedAt: capture.capturedAt,
                 systemUptime: capture.systemUptime,
                 timeZoneID: capture.timeZoneID,
                 latitude: capture.latitude,
                 longitude: capture.longitude,
                 altitude: capture.altitude,
                 horizontalAccuracy: capture.horizontalAccuracy,
                 heading: capture.heading,
                 deviceModel: capture.deviceModel,
                 systemVersion: capture.systemVersion,
                 appVersion: capture.appVersion,
                 stayID: stayID,
                 captureID: capture.id,
                 extras: capture.sealVersion >= 2 ? extraLines(for: capture) : nil,
                 extrasVersion: max(2, capture.sealVersion))
    }

    /// The extra lines (v2, plus the video length in v3), in a fixed order and locale-independent form.
    static func extraLines(for capture: Capture) -> [String] {
        func num(_ value: Double?, _ digits: Int) -> String {
            guard let value else { return "-" }
            return String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        func text(_ value: String?) -> String {
            guard let value, !value.isEmpty else { return "-" }
            return value.replacingOccurrences(of: "\n", with: " ")
        }
        func whole(_ value: Int?) -> String { value.map(String.init) ?? "-" }
        var lines = [
            "original=\(text(capture.originalHash))",
            "source=\(capture.imported ? "imported" : "live")",
            "timesrc=\(text(capture.timeSourceRaw))",
            "clockoffset=\(num(capture.clockOffsetSeconds, 1))",
            "rollback=\(capture.clockRollbackDetected ? "1" : "0")",
            "pitch=\(num(capture.pitchDegrees, 1))",
            "roll=\(num(capture.rollDegrees, 1))",
            "place=\(text(capture.placeLabel))",
            "lens=\(text(capture.lensLabel))",
            "iso=\(num(capture.isoValue, 0))",
            "exposure=\(num(capture.exposureSeconds, 6))",
            "px=\(whole(capture.pixelWidth))x\(whole(capture.pixelHeight))",
            "session=\(text(capture.sessionID))",
            "shot=\(whole(capture.sessionShot))",
        ]
        if capture.sealVersion >= 3 {
            lines.append("duration=\(num(capture.durationSeconds, 1))")
        }
        return lines
    }

    /// Checks one capture: its file bytes and its own seal.
    static func verify(_ capture: Capture) -> SealCheck {
        guard !capture.imported else { return .notSealed }
        guard let stayID = capture.stay?.id else { return .chainBroken }
        let url = capture.fileURL
        guard FileManager.default.fileExists(atPath: url.path) else { return .fileMissing }
        guard let hash = try? sha256(fileAt: url), hash == capture.fileHash else { return .fileChanged }
        // The untouched original is checked as well: it must still be there, bit for bit.
        if let originalURL = capture.originalURL, let originalHash = capture.originalHash {
            guard FileManager.default.fileExists(atPath: originalURL.path) else { return .fileMissing }
            guard let found = try? sha256(fileAt: originalURL), found == originalHash else { return .fileChanged }
        }
        let expected = seal(previous: capture.previousSeal, metadata: metadata(for: capture, stayID: stayID), fileHash: hash)
        return expected == capture.seal ? .valid : .chainBroken
    }

    /// Checks the whole chain of a stay in order.
    static func verifyChain(of stay: Stay) -> SealCheck {
        var previous = genesis
        for (index, capture) in stay.chain.enumerated() {
            guard capture.sequence == index + 1, capture.previousSeal == previous else { return .chainBroken }
            let result = verify(capture)
            guard result == .valid else { return result }
            previous = capture.seal
        }
        return .valid
    }

    /// One link of the chain as plain values, so the files can be hashed away from the main thread.
    private struct Link {
        let sequence: Int
        let previousSeal: String
        let seal: String
        let metadata: Metadata
        /// The sealed file first, then the untouched original when it is a separate file.
        let files: [(url: URL, hash: String)]
    }

    @MainActor
    private static func link(for capture: Capture, stayID: UUID) -> Link {
        var files = [(url: capture.fileURL, hash: capture.fileHash)]
        if let url = capture.originalURL, let hash = capture.originalHash { files.append((url: url, hash: hash)) }
        return Link(sequence: capture.sequence, previousSeal: capture.previousSeal, seal: capture.seal,
                    metadata: metadata(for: capture, stayID: stayID), files: files)
    }

    private static func check(_ link: Link, after previous: String) -> SealCheck {
        for file in link.files {
            guard FileManager.default.fileExists(atPath: file.url.path) else { return .fileMissing }
            guard (try? sha256(fileAt: file.url)) == file.hash else { return .fileChanged }
        }
        return seal(previous: previous, metadata: link.metadata, fileHash: link.files[0].hash) == link.seal ? .valid : .chainBroken
    }

    /// `verify` for one capture, with the hashing off the main thread. A long video takes seconds to read.
    @MainActor
    static func verifyInBackground(_ capture: Capture) async -> SealCheck {
        guard !capture.imported, let stay = capture.stay else { return verify(capture) }
        let link = link(for: capture, stayID: stay.id)
        let previous = capture.previousSeal
        return await Task.detached(priority: .userInitiated) { check(link, after: previous) }.value
    }

    /// The same check as `verifyChain`, without freezing the screen while large videos are hashed.
    @MainActor
    static func verifyChainInBackground(of stay: Stay) async -> SealCheck {
        let links = stay.chain.map { link(for: $0, stayID: stay.id) }
        return await Task.detached(priority: .userInitiated) { () -> SealCheck in
            var previous = genesis
            for (index, link) in links.enumerated() {
                guard link.sequence == index + 1, link.previousSeal == previous else { return .chainBroken }
                let result = check(link, after: previous)
                guard result == .valid else { return result }
                previous = link.seal
            }
            return .valid
        }.value
    }
}
