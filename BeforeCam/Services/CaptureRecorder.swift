import CoreLocation
import Foundation
import SwiftData

/// Turns freshly captured bytes into a sealed Capture.
@MainActor
enum CaptureRecorder {
    struct Context {
        var location: CLLocation?
        var heading: CLHeading?
    }

    /// Saves photo bytes exactly as given, hashes them and seals them into the stay's chain.
    @discardableResult
    static func recordPhoto(_ data: Data, stay: Stay, room: Room, phase: Phase,
                            context: Context, in modelContext: ModelContext,
                            store: EvidenceStore = .shared) throws -> Capture {
        let capture = Capture(phase: phase, kind: .photo)
        capture.fileName = "\(capture.id.uuidString).heic"
        if data.starts(with: [0xFF, 0xD8]) { capture.fileName = "\(capture.id.uuidString).jpg" }
        try store.write(data, fileName: capture.fileName)
        capture.byteCount = data.count
        capture.fileHash = Sealer.sha256(data)
        try seal(capture, stay: stay, room: room, context: context, in: modelContext)
        return capture
    }

    /// Moves a finished recording into the store and seals it.
    @discardableResult
    static func recordVideo(at url: URL, stay: Stay, room: Room, phase: Phase,
                            context: Context, in modelContext: ModelContext,
                            store: EvidenceStore = .shared) throws -> Capture {
        let capture = Capture(phase: phase, kind: .video)
        capture.fileName = "\(capture.id.uuidString).mov"
        let stored = try store.move(from: url, fileName: capture.fileName)
        capture.byteCount = (try? stored.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        capture.fileHash = try Sealer.sha256(fileAt: stored)
        try seal(capture, stay: stay, room: room, context: context, in: modelContext)
        return capture
    }

    /// Adds an older picture. It is stored and hashed, but marked as imported and kept out of the chain.
    @discardableResult
    static func importPhoto(_ data: Data, takenAt: Date?, stay: Stay, room: Room, phase: Phase,
                            in modelContext: ModelContext, store: EvidenceStore = .shared) throws -> Capture {
        let capture = Capture(phase: phase, kind: .photo)
        capture.imported = true
        capture.fileName = "\(capture.id.uuidString)-imported.\(imageExtension(for: data))"
        try store.write(data, fileName: capture.fileName)
        capture.byteCount = data.count
        capture.fileHash = Sealer.sha256(data)
        capture.capturedAt = takenAt ?? Date()
        capture.deviceModel = DeviceInfo.modelIdentifier
        capture.systemVersion = DeviceInfo.systemVersion
        capture.appVersion = DeviceInfo.appVersion
        modelContext.insert(capture)
        capture.stay = stay
        capture.room = room
        try modelContext.save()
        return capture
    }

    /// Picks a real file extension from the first bytes, so an imported original opens after export.
    static func imageExtension(for data: Data) -> String {
        let head = [UInt8](data.prefix(12))
        if head.count >= 3, head[0] == 0xFF, head[1] == 0xD8, head[2] == 0xFF { return "jpg" }
        if head.count >= 4, head[0] == 0x89, head[1] == 0x50, head[2] == 0x4E, head[3] == 0x47 { return "png" }
        if head.count >= 12, head[4] == 0x66, head[5] == 0x74, head[6] == 0x79, head[7] == 0x70 { return "heic" }
        return "jpg"
    }

    private static func seal(_ capture: Capture, stay: Stay, room: Room, context: Context,
                             in modelContext: ModelContext) throws {
        capture.capturedAt = Date()
        capture.systemUptime = ProcessInfo.processInfo.systemUptime
        capture.timeZoneID = TimeZone.current.identifier
        if let location = context.location, location.horizontalAccuracy >= 0 {
            capture.latitude = location.coordinate.latitude
            capture.longitude = location.coordinate.longitude
            capture.altitude = location.verticalAccuracy >= 0 ? location.altitude : nil
            capture.horizontalAccuracy = location.horizontalAccuracy
        }
        if let heading = context.heading, heading.headingAccuracy >= 0 {
            capture.heading = heading.trueHeading >= 0 ? heading.trueHeading : heading.magneticHeading
        }
        capture.deviceModel = DeviceInfo.modelIdentifier
        capture.systemVersion = DeviceInfo.systemVersion
        capture.appVersion = DeviceInfo.appVersion

        let chain = stay.chain
        capture.sequence = (chain.last?.sequence ?? 0) + 1
        capture.previousSeal = chain.last?.seal ?? Sealer.genesis
        let metadata = Sealer.metadata(for: capture, stayID: stay.id)
        capture.seal = Sealer.seal(previous: capture.previousSeal, metadata: metadata, fileHash: capture.fileHash)

        modelContext.insert(capture)
        capture.stay = stay
        capture.room = room
        try modelContext.save()
    }
}
