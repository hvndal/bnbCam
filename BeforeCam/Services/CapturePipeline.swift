import AVFoundation
import Combine
import CoreLocation
import Foundation
import SwiftData
import UIKit

/// The only way a picture or clip becomes evidence.
///
/// Order of work, for every capture:
/// 1. The camera's own bytes and the shutter time go to the inbox on disk (`CaptureJournal`).
/// 2. The proof copy is stamped and signed away from the main thread.
/// 3. The sealed record is saved. Only then is the inbox entry removed.
/// 4. Extras follow and may fail without risk: the time-stamped video copy, the copy in Photos.
///
/// It outlives the camera screen, so closing the camera never drops anything, and it works through
/// captures one at a time because each seal builds on the one before.
@MainActor
final class CapturePipeline: ObservableObject {
    static let shared = CapturePipeline()

    enum Notice: Equatable {
        case recovered(Int)
        case photosFailed
        case failed(String)
    }

    /// Captures taken but not sealed yet.
    @Published private(set) var inFlight = 0
    /// The capture sealed most recently in this run of the app.
    @Published private(set) var lastSealed: Capture?
    @Published var notice: Notice?
    /// Videos whose time-stamped copy is being made.
    @Published private(set) var stamping: Set<UUID> = []

    let journal: CaptureJournal
    private let store: EvidenceStore
    private var tail: Task<Void, Never>?
    private var recovering = false
    private var stampQueueRunning = false
    /// Recordings that are still being written by the camera. Recovery must leave them alone.
    private var liveRecordings: Set<UUID> = []

    init(store: EvidenceStore = .shared, inbox: URL? = nil) {
        self.store = store
        journal = CaptureJournal(directory: inbox ?? store.directory.appendingPathComponent("Inbox", isDirectory: true))
    }

    // MARK: - Photos

    /// Stores the camera's bytes, then stamps, signs and seals them. Throws only if the capture is not sealed;
    /// even then the picture stays in the inbox and is finished at the next launch.
    func save(_ photo: CapturedPhoto, entry draft: PendingCapture, stay: Stay, room: Room?,
              in context: ModelContext) async throws -> Capture {
        var entry = draft
        entry.capturedAt = photo.capturedAt
        entry.systemUptime = photo.systemUptime
        entry.mediaFileName = "\(entry.id.uuidString).\(CaptureRecorder.imageExtension(for: photo.data))"
        let staged = entry
        let data = photo.data
        let journal = journal

        inFlight += 1
        let background = BackgroundTime(name: "save-photo")
        defer {
            inFlight -= 1
            background.end()
        }
        try await Task.detached(priority: .userInitiated) { try journal.stage(staged, media: data) }.value
        let capture = try await inOrder {
            try await CaptureRecorder.sealPhoto(staged, data: data, stay: stay, room: room, in: context, store: self.store)
        }
        journal.clear(staged)
        finished(capture, in: context)
        return capture
    }

    // MARK: - Videos

    /// Registers a recording before the camera writes its first frame and returns the file it must write to.
    func beginRecording(_ draft: PendingCapture) throws -> (entry: PendingCapture, url: URL) {
        var entry = draft
        entry.mediaFileName = "\(entry.id.uuidString).mov"
        try journal.note(entry)
        liveRecordings.insert(entry.id)
        return (entry, journal.mediaURL(for: entry))
    }

    /// The first frame was written: this is the clip's real start time.
    func recordingStarted(_ id: UUID, at date: Date, uptime: Double) {
        guard var entry = journal.entry(for: id) else { return }
        entry.capturedAt = date
        entry.systemUptime = uptime
        try? journal.note(entry)
    }

    /// Runs however the recording ended. Returns nil when there was nothing usable to keep.
    @discardableResult
    func recordingFinished(_ id: UUID, result: RecordingResult, stay: Stay, room: Room?,
                           in context: ModelContext) async -> Capture? {
        defer { liveRecordings.remove(id) }
        guard let entry = journal.entry(for: id) else { return nil }
        inFlight += 1
        let background = BackgroundTime(name: "save-video")
        defer {
            inFlight -= 1
            background.end()
        }
        // The camera may report an error and still leave a playable file, so ask the file itself.
        let media = journal.mediaURL(for: entry)
        let measured = await VideoStamper.duration(of: media)
        guard let seconds = measured ?? (result.usable ? result.durationSeconds : nil), seconds > 0 else {
            if !journal.hasMedia(entry) { journal.clear(entry) }
            notice = .failed(L("capture.interrupted"))
            return nil
        }
        do {
            let capture = try await inOrder {
                try await CaptureRecorder.sealVideo(entry, media: media, duration: seconds, stay: stay, room: room,
                                                    in: context, store: self.store)
            }
            journal.clear(entry)
            finished(capture, in: context)
            return capture
        } catch {
            notice = .failed(L("capture.safe"))
            return nil
        }
    }

    // MARK: - Recovery

    /// Finishes whatever an earlier run could not: unsealed captures, missing video stamps, owed Photos copies.
    /// Runs at launch and whenever the app comes back to the front.
    func resume(in context: ModelContext) async {
        guard !recovering else { return }
        recovering = true
        defer { recovering = false }

        var recovered = 0
        for entry in journal.entries() where !liveRecordings.contains(entry.id) && inFlight == 0 {
            if await finish(entry, in: context) { recovered += 1 }
        }
        if recovered > 0 { notice = .recovered(recovered) }
        stampPendingVideos(in: context)
        await copyOwedToPhotos(in: context, askPermission: false)
    }

    private func finish(_ entry: PendingCapture, in context: ModelContext) async -> Bool {
        let id = entry.id
        // If the database cannot answer, touch nothing: guessing "not sealed" here could delete sealed files.
        guard let known = try? context.fetchCount(FetchDescriptor<Capture>(predicate: #Predicate { $0.id == id })) else {
            return false
        }
        if known > 0 {
            // Sealed already; the app stopped before tidying up.
            journal.clear(entry)
            return false
        }
        // A video may already have been moved into the store when the app stopped.
        let stored = store.url(for: "\(id.uuidString).mov")
        if !journal.hasMedia(entry), entry.kind == .video, FileManager.default.fileExists(atPath: stored.path) {
            try? FileManager.default.moveItem(at: stored, to: journal.mediaURL(for: entry))
        }
        guard journal.hasMedia(entry) else {
            journal.clear(entry)
            return false
        }
        let stayID = entry.stayID
        guard let matches = try? context.fetch(FetchDescriptor<Stay>(predicate: #Predicate { $0.id == stayID })) else {
            return false
        }
        store.deleteLeftovers(of: id)
        let stay = matches.first ?? QuickCapture.stay(in: context, on: entry.capturedAt)
        let room = stay.rooms.first { $0.id == entry.roomID }
        let media = journal.mediaURL(for: entry)
        do {
            let capture: Capture
            switch entry.kind {
            case .photo:
                let data = try Data(contentsOf: media)
                capture = try await inOrder {
                    try await CaptureRecorder.sealPhoto(entry, data: data, stay: stay, room: room, recovered: true,
                                                        in: context, store: self.store)
                }
            case .video:
                guard let seconds = await VideoStamper.duration(of: media), seconds > 0 else { return false }
                capture = try await inOrder {
                    try await CaptureRecorder.sealVideo(entry, media: media, duration: seconds, stay: stay, room: room,
                                                        recovered: true, in: context, store: self.store)
                }
            }
            journal.clear(entry)
            finished(capture, in: context)
            return true
        } catch {
            // Left in the inbox for the next try.
            return false
        }
    }

    // MARK: - After sealing

    private func finished(_ capture: Capture, in context: ModelContext) {
        lastSealed = capture
        if UserDefaults.standard.bool(forKey: CaptureRecorder.autoSaveKey) {
            capture.photosPending = true
            try? context.save()
        }
        if capture.kind == .video {
            // The copy for Photos waits for the stamp, so what lands there carries the time.
            stampPendingVideos(in: context, askPhotos: capture.photosPending)
        } else if capture.photosPending {
            Task { await copyOwedToPhotos(in: context, askPermission: true) }
        }
    }

    /// Makes the time-stamped copy of every video that lacks one, one after the other.
    func stampPendingVideos(in context: ModelContext, askPhotos: Bool = false) {
        guard !stampQueueRunning else { return }
        stampQueueRunning = true
        Task {
            var tried: Set<UUID> = []
            while let capture = nextUnstampedVideo(in: context, excluding: tried) {
                // Read once: the capture may be deleted while its copy is being made.
                let id = capture.id
                tried.insert(id)
                stamping.insert(id)
                let background = BackgroundTime(name: "stamp-video")
                await CaptureRecorder.makeStampedVideo(for: capture, in: context, store: store)
                stamping.remove(id)
                background.end()
            }
            // Before the copies below, so a video sealed during them starts its own run.
            stampQueueRunning = false
            await copyOwedToPhotos(in: context, askPermission: askPhotos)
        }
    }

    private func nextUnstampedVideo(in context: ModelContext, excluding tried: Set<UUID>) -> Capture? {
        let video = CaptureKind.video.rawValue
        let descriptor = FetchDescriptor<Capture>(
            // Earlier builds (below seal version 3) noted the end of the recording, not the first frame.
            // A running clock on those would be wrong, so they are left without one.
            predicate: #Predicate { $0.kindRaw == video && $0.stampedFileName == nil && !$0.imported && $0.sealVersion >= 3 },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
        )
        return ((try? context.fetch(descriptor)) ?? []).first { !tried.contains($0.id) }
    }

    /// Copies what is still owed to the Photos library. A failure is shown once and kept for a retry, never swallowed.
    func copyOwedToPhotos(in context: ModelContext, askPermission: Bool) async {
        guard askPermission || CaptureRecorder.canAddToPhotos else { return }
        let owed = (try? context.fetch(FetchDescriptor<Capture>(
            predicate: #Predicate { $0.photosPending },
            sortBy: [SortDescriptor(\.capturedAt)]
        ))) ?? []
        for capture in owed {
            // Another pass may have copied it, or the user may have deleted it, since the list was read.
            guard !capture.isDeleted, capture.modelContext != nil, capture.photosPending else { continue }
            // A video still waiting for its stamp is copied when the stamping run ends.
            if capture.kind == .video && capture.stampedFileName == nil && stampQueueRunning { continue }
            // Cleared first so two passes at once cannot add the same picture twice.
            capture.photosPending = false
            do {
                try await CaptureRecorder.saveToPhotos(capture)
                try? context.save()
            } catch CaptureRecorder.PhotoSaveError.fileMissing {
                // Nothing to copy, now or later. It must not hold up the others.
                try? context.save()
            } catch {
                guard !capture.isDeleted, capture.modelContext != nil else { continue }
                capture.photosPending = true
                try? context.save()
                notice = .photosFailed
                if case CaptureRecorder.PhotoSaveError.permissionDenied = error { return }
            }
        }
    }

    /// Runs one sealing job at a time, in the order they were asked for.
    private func inOrder<T>(_ work: @escaping @MainActor () async throws -> T) async throws -> T {
        let previous = tail
        let job = Task { @MainActor () async throws -> T in
            await previous?.value
            return try await work()
        }
        tail = Task { _ = try? await job.value }
        return try await job.value
    }
}

/// Asks iOS for time to finish when the app is sent to the background in the middle of a save.
@MainActor
private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// The place for pictures taken without setting anything up: one per day, no rooms, never counted as a property.
@MainActor
enum QuickCapture {
    static func stay(in context: ModelContext, on date: Date = .now) -> Stay {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let existing = (try? context.fetch(FetchDescriptor<Stay>(predicate: #Predicate { $0.isQuickCapture }))) ?? []
        if let today = existing.first(where: { calendar.isDate($0.checkIn, inSameDayAs: day) }) { return today }
        let stay = Stay(
            name: "\(L("quick.stayName")) · \(Formatters.date.string(from: date))",
            type: .rental,
            role: UserRole.current?.stayRole ?? .guest,
            scope: .freeform,
            checkIn: day,
            checkOut: day
        )
        stay.isQuickCapture = true
        context.insert(stay)
        try? context.save()
        return stay
    }
}
