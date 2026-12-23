import CoreLocation
import Foundation
import Photos
import SwiftData

/// Turns staged camera bytes into a tamper-evident, hardware-signed sealed Capture.
/// Called by `CapturePipeline`, which has already put the bytes safely on disk.
@MainActor
enum CaptureRecorder {
    static let autoSaveKey = "autoSaveToPhotos"
    /// Set once the camera has asked whether copies should also go to Photos.
    static let photosOfferSeenKey = "photosOfferSeen_v1"

    enum PhotoSaveError: LocalizedError {
        case permissionDenied
        case fileMissing

        var errorDescription: String? {
            switch self {
            case .permissionDenied: return L("photos.failed")
            case .fileMissing: return L("seal.fileMissing")
            }
        }
    }

    /// Saves every photo as TWO files and seals both:
    /// a) the untouched original: the camera's own HEIC/JPEG bytes written bit for bit, EXIF intact,
    ///    never re-encoded, cropped, filtered or drawn on;
    /// b) the watermarked proof copy: a separate JPEG with the evidence stamp burned in, full
    ///    EXIF/IPTC/GPS metadata and a Secure Enclave P-256 signature over the original's SHA-256.
    /// Hashing, drawing and writing run off the main thread, so the viewfinder never stutters.
    static func sealPhoto(_ entry: PendingCapture, data: Data, stay: Stay, room: Room?, recovered: Bool = false,
                          in modelContext: ModelContext, store: EvidenceStore = .shared) async throws -> Capture {
        try requireAlive(stay)
        let room = alive(room)
        let phase = Phase(rawValue: entry.phaseRaw) ?? .checkIn
        let position = chainPosition(in: stay)
        let input = ForensicImagePackager.CaptureInput(
            rawPhotoData: data,
            stayID: stay.id,
            stayName: stay.name,
            captureID: entry.id,
            sequence: position.sequence,
            phaseRaw: phase.rawValue,
            phaseDisplay: L(phase.labelKey),
            roomDisplay: room?.displayName ?? "",
            capturedAt: entry.capturedAt,
            systemUptime: entry.systemUptime,
            timeZoneID: entry.timeZoneID,
            location: entry.location,
            address: entry.address,
            headingDegrees: entry.headingDegrees,
            deviceModelID: DeviceInfo.modelIdentifier,
            deviceMarketingName: DeviceInfo.marketingName,
            systemVersion: DeviceInfo.systemVersion,
            appVersion: DeviceInfo.appVersion,
            previousSeal: position.previousSeal,
            burnInStamp: true,
            burnInLocation: entry.burnInLocation,
            proofCopyAsJPEG: true
        )
        let id = entry.id
        do {
            let written = try await Task.detached(priority: .userInitiated) { () -> WrittenPhoto in
                try autoreleasepool {
                    var packaged = ForensicImagePackager.packagePhoto(input)
                    // Drawing can fail when memory is tight for a moment. One more try before giving up on the stamp.
                    if !packaged.stamped { packaged = ForensicImagePackager.packagePhoto(input) }
                    let originalName = "\(id.uuidString)-original.\(imageExtension(for: data))"
                    try store.write(data, fileName: originalName)
                    let proofName = "\(id.uuidString)-proof.\(packaged.fileExtension)"
                    try store.write(packaged.data, fileName: proofName)
                    return WrittenPhoto(originalName: originalName, proofName: proofName,
                                        proofHash: Sealer.sha256(packaged.data), proofBytes: packaged.data.count,
                                        proof: packaged.proof, stamped: packaged.stamped)
                }
            }.value

            let capture = Capture(phase: phase, kind: .photo)
            capture.id = id
            capture.originalFileName = written.originalName
            capture.originalHash = written.proof.rawSensorSHA256
            capture.originalByteCount = data.count
            capture.fileName = written.proofName
            capture.byteCount = written.proofBytes
            capture.fileHash = written.proofHash
            capture.stampFailed = !written.stamped

            let optics = written.proof.optics
            capture.lensLabel = optics.lensModel
            capture.isoValue = optics.iso.map(Double.init)
            capture.exposureSeconds = optics.exposureTime
            capture.pixelWidth = optics.pixelWidth
            capture.pixelHeight = optics.pixelHeight
            capture.recoveredAt = recovered ? Date() : nil
            capture.sealVersion = 2

            try requireAlive(stay)
            try seal(capture, entry: entry, position: position, stay: stay, room: room, in: modelContext)
            return capture
        } catch {
            // The bytes are still in the inbox. Leave nothing half-written behind for the next try.
            store.deleteLeftovers(of: id)
            throw error
        }
    }

    /// Moves a finished recording into the store and seals it. The file is the camera's own; the time-stamped
    /// copy is made afterwards, so a failed export can never cost the evidence.
    static func sealVideo(_ entry: PendingCapture, media: URL, duration: Double, stay: Stay, room: Room?,
                          recovered: Bool = false, in modelContext: ModelContext,
                          store: EvidenceStore = .shared) async throws -> Capture {
        let name = "\(entry.id.uuidString).mov"
        let (hash, bytes) = try await Task.detached(priority: .userInitiated) { () -> (String, Int) in
            let hash = try Sealer.sha256(fileAt: media)
            let bytes = (try? media.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return (hash, bytes)
        }.value
        try requireAlive(stay)
        let stored = try store.move(from: media, fileName: name)
        do {
            let capture = Capture(phase: Phase(rawValue: entry.phaseRaw) ?? .checkIn, kind: .video)
            capture.id = entry.id
            capture.fileName = name
            capture.byteCount = bytes
            capture.fileHash = hash
            capture.durationSeconds = duration
            capture.recoveredAt = recovered ? Date() : nil
            capture.sealVersion = 3
            try seal(capture, entry: entry, position: chainPosition(in: stay), stay: stay, room: room, in: modelContext)
            return capture
        } catch {
            // Back to the inbox, so the clip is found again.
            try? FileManager.default.moveItem(at: stored, to: media)
            throw error
        }
    }

    /// Makes the copy with the running clock. Does nothing to the sealed recording.
    static func makeStampedVideo(for capture: Capture, in modelContext: ModelContext, store: EvidenceStore = .shared) async {
        let source = store.url(for: capture.fileName)
        guard capture.stampedFileName == nil, FileManager.default.fileExists(atPath: source.path) else { return }
        let showLocation = UserDefaults.standard.object(forKey: "burnInLocation") as? Bool ?? true
        let names = [capture.stay?.name ?? "", capture.room?.displayName ?? ""].filter { !$0.isEmpty }
        let stamp = VideoStamper.Stamp(
            start: capture.capturedAt,
            timeZoneID: capture.timeZoneID,
            title: (["BEFORECAM", "#\(capture.sequence)", L(capture.phase.labelKey)] + names).joined(separator: " · ").uppercased(),
            place: VideoStampText.placeLine(address: capture.placeLabel, latitude: capture.latitude,
                                            longitude: capture.longitude, showLocation: showLocation),
            footer: "SHA-256 \(capture.fileHash.prefix(12))…  ·  \(capture.deviceModel)"
        )
        let name = "\(capture.id.uuidString)-stamped.mp4"
        let destination = store.url(for: name)
        do {
            try await VideoStamper.render(source, stamp: stamp, to: destination)
            let hash = try await Task.detached(priority: .utility) { try Sealer.sha256(fileAt: destination) }.value
            // The stay may have been deleted while the copy was being made.
            guard !capture.isDeleted, capture.modelContext != nil else {
                store.delete(fileName: name)
                return
            }
            capture.stampedFileName = name
            capture.stampedHash = hash
            capture.stampFailed = false
            try modelContext.save()
        } catch {
            store.delete(fileName: name)
            guard !capture.isDeleted, capture.modelContext != nil else { return }
            // Tried again at the next launch. Until then the detail screen says the stamp is missing.
            capture.stampedFileName = nil
            capture.stampFailed = true
            try? modelContext.save()
        }
    }

    enum SealError: Error { case stayDeleted }

    /// The user may delete a stay or room while a capture for it is still being saved.
    /// The capture then stays in the inbox and is filed under Quick captures at the next launch.
    private static func requireAlive(_ stay: Stay) throws {
        guard !stay.isDeleted, stay.modelContext != nil else { throw SealError.stayDeleted }
    }

    private static func alive(_ room: Room?) -> Room? {
        guard let room, !room.isDeleted, room.modelContext != nil else { return nil }
        return room
    }

    private struct WrittenPhoto {
        let originalName: String
        let proofName: String
        let proofHash: String
        let proofBytes: Int
        let proof: ForensicImagePackager.EmbeddedProof
        let stamped: Bool
    }

    private static func chainPosition(in stay: Stay) -> (sequence: Int, previousSeal: String) {
        let last = stay.chain.last
        return ((last?.sequence ?? 0) + 1, last?.seal ?? Sealer.genesis)
    }

    /// Adds an older picture. It is stored and hashed, but marked as imported and kept out of the chain.
    @discardableResult
    static func importPhoto(_ data: Data, takenAt: Date?, stay: Stay, room: Room?, phase: Phase,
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
        do {
            try insert(capture, stay: stay, room: room, in: modelContext)
        } catch {
            store.delete(fileName: capture.fileName)
            throw error
        }
        return capture
    }

    static var canAddToPhotos: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        return status == .authorized || status == .limited
    }

    /// Asks once, at the moment the user turns copies on, so a later save never fails on a question nobody saw.
    static func requestPhotosAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return status == .authorized || status == .limited
    }

    /// Saves the exact sealed media file bytes directly into the iPhone Photos library without re-encoding,
    /// placing it in a dedicated "BeforeCam" album when permitted and preserving every embedded EXIF,
    /// IPTC, GPS, optical sensor, and Secure Enclave signature tag intact.
    static func saveToPhotos(_ capture: Capture) async throws {
        // Videos go out with the running clock when that copy exists.
        let url = capture.presentationURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw PhotoSaveError.fileMissing
        }
        guard await requestPhotosAccess() else {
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
        capture.photosPending = false
        capture.photosSavedAt = Date()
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

    private static func seal(_ capture: Capture, entry: PendingCapture, position: (sequence: Int, previousSeal: String),
                             stay: Stay, room: Room?, in modelContext: ModelContext) throws {
        capture.capturedAt = entry.capturedAt
        capture.systemUptime = entry.systemUptime
        capture.timeZoneID = entry.timeZoneID
        capture.latitude = entry.latitude
        capture.longitude = entry.longitude
        capture.altitude = entry.altitude
        capture.horizontalAccuracy = entry.horizontalAccuracy
        capture.heading = entry.headingDegrees
        capture.deviceModel = DeviceInfo.modelIdentifier
        capture.systemVersion = DeviceInfo.systemVersion
        capture.appVersion = DeviceInfo.appVersion

        capture.timeSourceRaw = entry.timeSourceRaw
        capture.clockOffsetSeconds = entry.clockOffsetSeconds
        capture.clockRollbackDetected = entry.clockRollbackDetected
        capture.pitchDegrees = entry.pitchDegrees
        capture.rollDegrees = entry.rollDegrees
        if let address = entry.address, !address.isEmpty { capture.placeLabel = address }
        capture.sessionID = entry.sessionID
        capture.sessionShot = entry.sessionShot

        capture.sequence = position.sequence
        capture.previousSeal = position.previousSeal
        let metadata = Sealer.metadata(for: capture, stayID: stay.id)
        capture.seal = Sealer.seal(previous: capture.previousSeal, metadata: metadata, fileHash: capture.fileHash)
        try insert(capture, stay: stay, room: room, in: modelContext)
    }

    /// Saves a new record, and takes it out again if the database refuses it: a record that exists only in memory
    /// would look saved until the next launch.
    private static func insert(_ capture: Capture, stay: Stay, room: Room?, in modelContext: ModelContext) throws {
        try requireAlive(stay)
        modelContext.insert(capture)
        capture.stay = stay
        capture.room = alive(room)
        do {
            try modelContext.save()
        } catch {
            capture.stay = nil
            capture.room = nil
            modelContext.delete(capture)
            throw error
        }
    }
}

extension PendingCapture {
    /// Everything the phone knows at the shutter press. Bytes and exact times are filled in by the camera.
    @MainActor
    static func now(kind: Kind, stay: Stay, room: Room?, phase: Phase, location: CLLocation?, heading: CLHeading?,
                    address: String?, pitch: Double?, roll: Double?, clock: ClockReading, burnInLocation: Bool,
                    sessionID: String, shot: Int) -> PendingCapture {
        let fix = location.flatMap { $0.horizontalAccuracy >= 0 ? $0 : nil }
        let degrees: Double? = heading.flatMap { reading in
            guard reading.headingAccuracy >= 0 else { return nil }
            let value = reading.trueHeading >= 0 ? reading.trueHeading : reading.magneticHeading
            return value >= 0 ? value : nil
        }
        return PendingCapture(
            id: UUID(),
            kind: kind,
            mediaFileName: "",
            stayID: stay.id,
            roomID: room?.id,
            phaseRaw: phase.rawValue,
            capturedAt: Date(),
            systemUptime: ProcessInfo.processInfo.systemUptime,
            timeZoneID: TimeZone.current.identifier,
            latitude: fix?.coordinate.latitude,
            longitude: fix?.coordinate.longitude,
            altitude: fix.flatMap { $0.verticalAccuracy >= 0 ? $0.altitude : nil },
            horizontalAccuracy: fix?.horizontalAccuracy,
            verticalAccuracy: fix?.verticalAccuracy,
            headingDegrees: degrees,
            address: address,
            pitchDegrees: pitch,
            rollDegrees: roll,
            timeSourceRaw: clock.source.rawValue,
            clockOffsetSeconds: clock.offsetSeconds,
            clockRollbackDetected: clock.rollbackDetected,
            burnInLocation: burnInLocation,
            sessionID: sessionID,
            sessionShot: shot
        )
    }

    var location: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            altitude: altitude ?? 0,
            horizontalAccuracy: horizontalAccuracy ?? 0,
            verticalAccuracy: altitude == nil ? -1 : (verticalAccuracy ?? 0),
            timestamp: capturedAt
        )
    }
}
