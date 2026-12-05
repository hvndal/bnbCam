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

        /// Language-neutral, stable text form. Never localized.
        var canonical: String {
            func num(_ value: Double?, _ digits: Int) -> String {
                guard let value else { return "-" }
                return String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
            }
            return [
                "v1",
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
            ].joined(separator: "\n")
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
                 captureID: capture.id)
    }

    /// Checks one capture: its file bytes and its own seal.
    static func verify(_ capture: Capture) -> SealCheck {
        guard !capture.imported else { return .notSealed }
        guard let stayID = capture.stay?.id else { return .chainBroken }
        let url = capture.fileURL
        guard FileManager.default.fileExists(atPath: url.path) else { return .fileMissing }
        guard let hash = try? sha256(fileAt: url), hash == capture.fileHash else { return .fileChanged }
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
}
