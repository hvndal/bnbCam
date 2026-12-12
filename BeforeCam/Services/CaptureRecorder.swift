import CoreLocation
import Foundation
import Photos
import SwiftData

/// Turns freshly captured bytes into a tamper-evident, hardware-signed sealed Capture
/// with real visual + EXIF/IPTC/GPS forensic proof embedded directly inside the saved image file.
@MainActor
enum CaptureRecorder {
    static let autoSaveKey = "autoSaveToPhotos"

    struct Context {
        var location: CLLocation?
        var heading: CLHeading?
        var address: String? = nil
        var burnInStamp: Bool = true
        var burnInLocation: Bool = true
    }

    enum PhotoSaveError: LocalizedError {
        case permissionDenied
        case fileMissing

        var errorDescription: String? {
            switch self {
            case .permissionDenied: return L("permission.photos.detail")
            case .fileMissing: return L("seal.fileMissing")
            }
        }
    }

    /// Packages the photo with real sensor EXIF optics, burned-in forensic stamp (when enabled),
    /// full EXIF/IPTC/GPS metadata, and a Secure Enclave P-256 hardware signature, then hashes and chains it.
    @discardableResult
    static func recordPhoto(_ data: Data, stay: Stay, room: Room, phase: Phase,
                            context: Context, in modelContext: ModelContext,
                            store: EvidenceStore = .shared) throws -> Capture {
        let capture = Capture(phase: phase, kind: .photo)
        let now = Date()
        let uptime = ProcessInfo.processInfo.systemUptime
        let tzID = TimeZone.current.identifier
        let devID = DeviceInfo.modelIdentifier
        let devName = DeviceInfo.marketingName
        let osVer = DeviceInfo.systemVersion
        let appVer = DeviceInfo.appVersion

        let chain = stay.chain
        let nextSequence = (chain.last?.sequence ?? 0) + 1
        let prevSeal = chain.last?.seal ?? Sealer.genesis

        let headingDeg: Double? = {
            guard let h = context.heading, h.headingAccuracy >= 0 else { return nil }
            let deg = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading
            return deg >= 0 ? deg : nil
        }()

        let packaged = ForensicImagePackager.packagePhoto(
            ForensicImagePackager.CaptureInput(
                rawPhotoData: data,
                stayID: stay.id,
                stayName: stay.name,
                captureID: capture.id,
                sequence: nextSequence,
                phaseRaw: phase.rawValue,
                phaseDisplay: L(phase.labelKey),
                roomDisplay: room.displayName,
                capturedAt: now,
                systemUptime: uptime,
                timeZoneID: tzID,
                location: context.location,
                address: context.address,
                headingDegrees: headingDeg,
                deviceModelID: devID,
                deviceMarketingName: devName,
                systemVersion: osVer,
                appVersion: appVer,
                previousSeal: prevSeal,
                burnInStamp: context.burnInStamp,
                burnInLocation: context.burnInLocation
            )
        )

        capture.fileName = "\(capture.id.uuidString).\(packaged.fileExtension)"
        try store.write(packaged.data, fileName: capture.fileName)
        capture.byteCount = packaged.data.count
        capture.fileHash = Sealer.sha256(packaged.data)

        try seal(
            capture,
            stay: stay,
            room: room,
            context: context,
            capturedAt: now,
            systemUptime: uptime,
            timeZoneID: tzID,
            sequence: nextSequence,
            previousSeal: prevSeal,
            in: modelContext
        )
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

        let chain = stay.chain
        let nextSequence = (chain.last?.sequence ?? 0) + 1
        let prevSeal = chain.last?.seal ?? Sealer.genesis

        try seal(
            capture,
            stay: stay,
            room: room,
            context: context,
            capturedAt: Date(),
            systemUptime: ProcessInfo.processInfo.systemUptime,
            timeZoneID: TimeZone.current.identifier,
            sequence: nextSequence,
            previousSeal: prevSeal,
            in: modelContext
        )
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

    /// Saves the exact sealed media file bytes directly into the iPhone Photos library without re-encoding,
    /// placing it in a dedicated "BeforeCam" album when permitted and preserving every embedded EXIF,
    /// IPTC, GPS, optical sensor, and Secure Enclave signature tag intact.
    static func saveToPhotos(_ capture: Capture) async throws {
        let url = capture.fileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw PhotoSaveError.fileMissing
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw PhotoSaveError.permissionDenied
        }
        let resourceType: PHAssetResourceType = (capture.kind == .video) ? .video : .photo
        let album = existingBeforeCamAlbum()

        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = false
            request.addResource(with: resourceType, fileURL: url, options: options)
            if let placeholder = request.placeholderForCreatedAsset {
                if let album, let albumChange = PHAssetCollectionChangeRequest(for: album) {
                    albumChange.addAssets([placeholder] as NSArray)
                } else if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized {
                    let createAlbum = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "BeforeCam")
                    createAlbum.addAssets([placeholder] as NSArray)
                }
            }
        }
    }

    private static func existingBeforeCamAlbum() -> PHAssetCollection? {
        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else { return nil }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", "BeforeCam")
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options).firstObject
    }

    /// Picks a real file extension from the first bytes, so an imported original opens after export.
    nonisolated static func imageExtension(for data: Data) -> String {
        let head = [UInt8](data.prefix(12))
        if head.count >= 3, head[0] == 0xFF, head[1] == 0xD8, head[2] == 0xFF { return "jpg" }
        if head.count >= 4, head[0] == 0x89, head[1] == 0x50, head[2] == 0x4E, head[3] == 0x47 { return "png" }
        if head.count >= 12, head[4] == 0x66, head[5] == 0x74, head[6] == 0x79, head[7] == 0x70 { return "heic" }
        return "jpg"
    }

    private static func seal(_ capture: Capture, stay: Stay, room: Room, context: Context,
                             capturedAt: Date, systemUptime: Double, timeZoneID: String,
                             sequence: Int, previousSeal: String,
                             in modelContext: ModelContext) throws {
        capture.capturedAt = capturedAt
        capture.systemUptime = systemUptime
        capture.timeZoneID = timeZoneID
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

        capture.sequence = sequence
        capture.previousSeal = previousSeal
        let metadata = Sealer.metadata(for: capture, stayID: stay.id)
        capture.seal = Sealer.seal(previous: capture.previousSeal, metadata: metadata, fileHash: capture.fileHash)

        modelContext.insert(capture)
        capture.stay = stay
        capture.room = room
        try modelContext.save()
    }
}
