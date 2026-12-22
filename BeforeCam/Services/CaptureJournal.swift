import Foundation

/// Everything known about a capture at the shutter press. It is written next to the camera's bytes before
/// anything else happens, so a crash, a phone call or a closed camera can never lose the capture or its real time.
struct PendingCapture: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case photo, video }

    var id: UUID
    var kind: Kind
    /// File name of the camera's own bytes inside the inbox.
    var mediaFileName: String
    var stayID: UUID
    /// Nil for a free-form capture.
    var roomID: UUID?
    var phaseRaw: String

    /// The shutter moment for a photo, the first recorded frame for a video. Never the time of saving.
    var capturedAt: Date
    var systemUptime: Double
    var timeZoneID: String

    var latitude: Double?
    var longitude: Double?
    var altitude: Double?
    var horizontalAccuracy: Double?
    var verticalAccuracy: Double?
    var headingDegrees: Double?
    var address: String?
    var pitchDegrees: Double?
    var rollDegrees: Double?

    var timeSourceRaw: String
    var clockOffsetSeconds: Double?
    var clockRollbackDetected: Bool

    var burnInLocation: Bool
    var sessionID: String?
    var sessionShot: Int?
}

/// The inbox on disk. A capture lives here from the moment the camera hands it over until its sealed
/// record is saved. Whatever is still here at the next launch is finished by `CapturePipeline`.
///
/// Pure file logic with no camera, database or UI, so it is unit tested.
final class CaptureJournal {
    enum JournalError: Error { case emptyMedia }

    let directory: URL
    private let fileManager = FileManager.default

    init(directory: URL) {
        self.directory = directory
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func mediaURL(for entry: PendingCapture) -> URL {
        directory.appendingPathComponent(entry.mediaFileName, isDirectory: false)
    }

    private func recordURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json", isDirectory: false)
    }

    /// Writes the small record, then the camera's bytes. In this order a full disk can never leave bytes that
    /// recovery cannot find; a record without bytes is simply dropped. After an error nothing is left behind,
    /// so an entry in the inbox always means the capture is safe.
    func stage(_ entry: PendingCapture, media: Data) throws {
        guard !media.isEmpty else { throw JournalError.emptyMedia }
        try note(entry)
        do {
            try media.write(to: mediaURL(for: entry), options: Self.writeOptions)
        } catch {
            clear(entry)
            throw error
        }
    }

    /// Writes or refreshes the record alone. A recording writes its own media file straight into the inbox.
    func note(_ entry: PendingCapture) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(entry).write(to: recordURL(for: entry.id), options: Self.writeOptions)
    }

    func entry(for id: UUID) -> PendingCapture? {
        guard let data = try? Data(contentsOf: recordURL(for: id)) else { return nil }
        return try? JSONDecoder().decode(PendingCapture.self, from: data)
    }

    /// Unfinished captures, oldest first, so recovered shots join the seal chain in the order they were taken.
    func entries() -> [PendingCapture] {
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        return names
            .filter { $0.hasSuffix(".json") }
            .compactMap { UUID(uuidString: String($0.dropLast(5))) }
            .compactMap(entry(for:))
            .sorted { ($0.capturedAt, $0.systemUptime) < ($1.capturedAt, $1.systemUptime) }
    }

    func hasMedia(_ entry: PendingCapture) -> Bool {
        let attributes = try? fileManager.attributesOfItem(atPath: mediaURL(for: entry).path)
        return ((attributes?[.size] as? NSNumber)?.int64Value ?? 0) > 0
    }

    /// Call only after the sealed record is saved. The media goes first: a crash in between leaves
    /// a record without media, which recovery recognises as already finished.
    func clear(_ entry: PendingCapture) {
        try? fileManager.removeItem(at: mediaURL(for: entry))
        try? fileManager.removeItem(at: recordURL(for: entry.id))
    }

    /// Drops the unfinished captures of a stay the user has deleted.
    func discard(stayID: UUID) {
        for entry in entries() where entry.stayID == stayID { clear(entry) }
    }

    #if os(iOS)
    private static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    #else
    private static let writeOptions: Data.WritingOptions = [.atomic]
    #endif
}

/// Free-space rules. A full phone is the one case where a capture cannot be written at all,
/// so the camera refuses up front instead of failing afterwards.
enum StorageGuard {
    static let photoReserve: Int64 = 80 * 1_024 * 1_024
    static let videoReserve: Int64 = 500 * 1_024 * 1_024

    static func canCapture(video: Bool, freeBytes: Int64?) -> Bool {
        guard let freeBytes else { return true }
        return freeBytes >= (video ? videoReserve : photoReserve)
    }

    #if os(iOS)
    static func freeBytes(at url: URL) -> Int64? {
        try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
    }
    #endif
}

/// The text printed on every frame of the time-stamped video copy. Language-neutral, like the photo stamp.
enum VideoStampText {
    /// Wall-clock time of a frame: the recording's first frame plus the position in the clip.
    static func frameDate(start: Date, offset: Double) -> Date {
        start.addingTimeInterval(max(0, offset.isFinite ? offset : 0))
    }

    static func clockLine(start: Date, offset: Double, timeZoneID: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss xxx"
        return formatter.string(from: frameDate(start: start, offset: offset))
    }

    static func placeLine(address: String?, latitude: Double?, longitude: Double?, showLocation: Bool) -> String? {
        guard showLocation else { return nil }
        var parts: [String] = []
        if let address, !address.isEmpty { parts.append(address) }
        if let latitude, let longitude {
            parts.append(String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
