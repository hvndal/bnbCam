import SwiftData
import UIKit
import XCTest
@testable import BeforeCam

/// "A picture that was taken is never lost", and the free-form rules around it.
@MainActor
final class CaptureSafetyTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func pending(stay: UUID = UUID(), at time: TimeInterval = 1_800_000_000,
                         kind: PendingCapture.Kind = .photo) -> PendingCapture {
        let id = UUID()
        return PendingCapture(id: id, kind: kind, mediaFileName: "\(id.uuidString).jpg", stayID: stay, roomID: nil,
                              phaseRaw: Phase.checkIn.rawValue, capturedAt: Date(timeIntervalSince1970: time),
                              systemUptime: 42, timeZoneID: "UTC", timeSourceRaw: TimeSource.device.rawValue,
                              clockRollbackDetected: false, burnInLocation: true)
    }

    private func context() throws -> ModelContext {
        let container = try ModelContainer(for: Stay.self, Room.self, Capture.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    // MARK: Journal

    func testStagedCaptureSurvivesARelaunch() throws {
        let entry = pending()
        try CaptureJournal(directory: folder).stage(entry, media: Data([1, 2, 3]))
        let afterRelaunch = CaptureJournal(directory: folder)
        XCTAssertEqual(afterRelaunch.entries(), [entry])
        XCTAssertEqual(try Data(contentsOf: afterRelaunch.mediaURL(for: entry)), Data([1, 2, 3]))
        afterRelaunch.clear(entry)
        XCTAssertTrue(afterRelaunch.entries().isEmpty)
    }

    func testEmptyPhotoIsRefusedInsteadOfPretendingToBeSaved() {
        XCTAssertThrowsError(try CaptureJournal(directory: folder).stage(pending(), media: Data()))
    }

    func testDeletingAStayDropsItsUnfinishedCaptures() throws {
        let journal = CaptureJournal(directory: folder)
        let gone = pending(), kept = pending()
        try journal.stage(gone, media: Data([1]))
        try journal.stage(kept, media: Data([2]))
        journal.discard(stayID: gone.stayID)
        XCTAssertEqual(journal.entries().map(\.id), [kept.id])
    }

    // MARK: Sealing and recovery

    func testPhotoWithoutARoomIsSealedAndVerifies() async throws {
        let context = try context()
        let stay = QuickCapture.stay(in: context)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 48)).image { $0.fill(CGRect(x: 0, y: 0, width: 64, height: 48)) }
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
        let entry = pending(stay: stay.id)
        let capture = try await CaptureRecorder.sealPhoto(entry, data: data, stay: stay, room: nil, in: context)
        defer { EvidenceStore.shared.deleteFiles(of: capture) }
        XCTAssertNil(capture.room)
        XCTAssertEqual(capture.id, entry.id)
        XCTAssertEqual(capture.capturedAt, entry.capturedAt, "The sealed time is the shutter time, not the saving time")
        XCTAssertFalse(capture.stampFailed)
        XCTAssertEqual(Sealer.verify(capture), .valid)
        XCTAssertEqual(stay.unfiledCaptures().map(\.id), [capture.id])
    }

    func testUnfinishedPhotoIsFinishedAtTheNextLaunch() async throws {
        let context = try context()
        let stay = Stay(name: "Beach House", type: .rental, role: .guest, checkIn: .now, checkOut: .now)
        context.insert(stay)
        try context.save()
        let store = EvidenceStore.shared
        // Its own inbox, so the host app cannot finish the entry first.
        let pipeline = CapturePipeline(store: store, inbox: folder)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 48)).image { $0.fill(CGRect(x: 0, y: 0, width: 64, height: 48)) }
        let entry = pending(stay: stay.id)
        try pipeline.journal.stage(entry, media: try XCTUnwrap(image.jpegData(compressionQuality: 0.9)))
        defer { pipeline.journal.clear(entry) }

        await pipeline.resume(in: context)

        let capture = try XCTUnwrap(stay.captures.first { $0.id == entry.id })
        defer { store.deleteFiles(of: capture) }
        XCTAssertNotNil(capture.recoveredAt)
        XCTAssertEqual(capture.capturedAt, entry.capturedAt)
        XCTAssertNil(pipeline.journal.entry(for: entry.id))
        XCTAssertEqual(Sealer.verify(capture), .valid)
    }

    func testVideoLengthIsPartOfItsSeal() {
        let capture = Capture(phase: .checkIn, kind: .video)
        capture.sealVersion = 3
        capture.durationSeconds = 12.3
        let first = Sealer.metadata(for: capture, stayID: UUID()).canonical
        XCTAssertTrue(first.hasPrefix("v3\n"))
        XCTAssertTrue(first.hasSuffix("duration=12.3"))
        capture.sealVersion = 2
        let older = Sealer.metadata(for: capture, stayID: UUID()).canonical
        XCTAssertTrue(older.hasPrefix("v2\n"), "Seals made by earlier builds keep their exact text")
        XCTAssertFalse(older.contains("duration="))
    }

    // MARK: Stamp and storage

    func testVideoClockRunsWithTheClip() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(VideoStampText.clockLine(start: start, offset: 0, timeZoneID: "UTC"), "2027-01-15 08:00:00 +00:00")
        XCTAssertEqual(VideoStampText.clockLine(start: start, offset: 61.4, timeZoneID: "UTC"), "2027-01-15 08:01:01 +00:00")
    }

    func testStorageCheckWarnsBeforeTheShot() {
        XCTAssertTrue(StorageGuard.canCapture(video: false, freeBytes: nil))
        XCTAssertTrue(StorageGuard.canCapture(video: false, freeBytes: 200 << 20))
        XCTAssertFalse(StorageGuard.canCapture(video: true, freeBytes: 200 << 20))
        XCTAssertFalse(StorageGuard.canCapture(video: false, freeBytes: 10 << 20))
    }

    // MARK: Free-form and skipped rooms

    func testSkippedRoomsAreNeverAskedFor() throws {
        let context = try context()
        let stay = Stay(name: "Flat", type: .rental, role: .guest, checkIn: .now, checkOut: .now)
        context.insert(stay)
        for (index, template) in [RoomTemplate.kitchen, .bedroom, .bathroom].enumerated() {
            let room = Room(template: template, order: index)
            context.insert(room)
            room.stay = stay
        }
        stay.orderedRooms[1].skipped = true
        XCTAssertEqual(stay.activeRooms.count, 2)
        XCTAssertEqual(stay.nextOpenRoom(for: .checkIn)?.order, 0)
        XCTAssertEqual(stay.nextOpenRoom(for: .checkIn, after: stay.orderedRooms[0])?.order, 2)
    }

    func testQuickCapturesDoNotUseUpAPlan() throws {
        let context = try context()
        let stay = QuickCapture.stay(in: context)
        XCTAssertTrue(PlanRules.activePlaces(in: [stay]).isEmpty)
        XCTAssertEqual(QuickCapture.stay(in: context).id, stay.id, "One per day, not one per picture")
    }

    func testStampedCopySitsNextToItsOriginal() {
        let capture = Capture(phase: .checkIn, kind: .photo)
        capture.fileName = "x-proof.jpg"
        XCTAssertEqual(ReportBuilder.stampedCopyPath(for: capture, original: "A/B/001_Kitchen.heic"), "A/B/001_Kitchen_time-stamped.jpg")
    }
}
