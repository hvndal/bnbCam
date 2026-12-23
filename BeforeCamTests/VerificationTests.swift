import XCTest
@testable import BeforeCam

/// Clock checks, seal format v2, claim deadlines, export naming and the review prompt rule.
/// All pure logic: no camera, network or StoreKit needed.
@MainActor
final class VerificationTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Clock sanity

    func testOfflineClockIsDeviceTime() {
        var sanity = ClockSanity()
        sanity.beginSession(now: t0, uptime: 100)
        let reading = sanity.reading(now: t0.addingTimeInterval(30), uptime: 130)
        XCTAssertEqual(reading.source, .device)
        XCTAssertNil(reading.offsetSeconds)
        XCTAssertFalse(reading.rollbackDetected)
    }

    func testFreshNetworkCheckVerifiesTime() {
        var sanity = ClockSanity()
        sanity.beginSession(now: t0, uptime: 100)
        sanity.sync = .init(networkTime: t0.addingTimeInterval(-2), deviceTime: t0, uptime: 100)
        let reading = sanity.reading(now: t0.addingTimeInterval(60), uptime: 160)
        XCTAssertEqual(reading.source, .network)
        XCTAssertEqual(reading.offsetSeconds ?? 0, 2, accuracy: 0.001)
    }

    func testClockSetBackMidSessionIsFlaggedAndStaysFlagged() {
        var sanity = ClockSanity()
        sanity.beginSession(now: t0, uptime: 100)
        sanity.sync = .init(networkTime: t0, deviceTime: t0, uptime: 100)
        // Ten minutes of uptime passed, but the wall clock went back a day.
        let rolled = sanity.reading(now: t0.addingTimeInterval(-86_400), uptime: 700)
        XCTAssertTrue(rolled.rollbackDetected)
        XCTAssertEqual(rolled.source, .device)
        // Putting the clock right again does not clear the flag within the session.
        let later = sanity.reading(now: t0.addingTimeInterval(660), uptime: 760)
        XCTAssertTrue(later.rollbackDetected)
        XCTAssertEqual(later.source, .device)
    }

    func testDeviceSleepIsNotARollback() {
        var sanity = ClockSanity()
        sanity.beginSession(now: t0, uptime: 100)
        // Uptime pauses during sleep, so the wall clock may run ahead of it.
        let reading = sanity.reading(now: t0.addingTimeInterval(3_600), uptime: 160)
        XCTAssertFalse(reading.rollbackDetected)
    }

    func testClockFarFromNetworkTimeIsNotVerified() {
        var sanity = ClockSanity()
        sanity.beginSession(now: t0, uptime: 100)
        sanity.sync = .init(networkTime: t0, deviceTime: t0, uptime: 100)
        let reading = sanity.reading(now: t0.addingTimeInterval(60 + 3_600), uptime: 160)
        XCTAssertEqual(reading.source, .device)
    }

    func testOldNetworkCheckExpires() {
        var sanity = ClockSanity()
        sanity.beginSession(now: t0, uptime: 100)
        sanity.sync = .init(networkTime: t0, deviceTime: t0, uptime: 100)
        let age = ClockSanity.syncLifetime + 60
        let reading = sanity.reading(now: t0.addingTimeInterval(age), uptime: 100 + age)
        XCTAssertEqual(reading.source, .device)
        XCTAssertTrue(sanity.needsRefresh(uptime: 100 + age))
    }

    func testHTTPDateHeaderParses() {
        let date = ClockSanity.parseHTTPDate("Sun, 13 Dec 2026 10:51:29 GMT")
        XCTAssertEqual(date.map { Sealer.iso8601.string(from: $0) }, "2026-12-13T10:51:29.000Z")
        XCTAssertNil(ClockSanity.parseHTTPDate("yesterday"))
    }

    // MARK: Seal format

    private func metadata(extras: [String]?) -> Sealer.Metadata {
        Sealer.Metadata(sequence: 1, phase: "checkIn", kind: "photo",
                        capturedAt: t0, systemUptime: 12.5, timeZoneID: "UTC",
                        latitude: nil, longitude: nil, altitude: nil, horizontalAccuracy: nil, heading: nil,
                        deviceModel: "iPhone17,1", systemVersion: "26.1", appVersion: "1.0.0 (1)",
                        stayID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                        captureID: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                        extras: extras)
    }

    func testV2SealCoversTheExtraLines() {
        let v1 = metadata(extras: nil)
        let v2 = metadata(extras: ["orig=abc", "timesrc=network"])
        XCTAssertTrue(v1.canonical.hasPrefix("v1\n"))
        XCTAssertTrue(v2.canonical.hasPrefix("v2\n"))
        XCTAssertTrue(v2.canonical.hasSuffix("orig=abc\ntimesrc=network"))
        let hash = String(repeating: "a", count: 64)
        let sealA = Sealer.seal(previous: Sealer.genesis, metadata: v2, fileHash: hash)
        let sealB = Sealer.seal(previous: Sealer.genesis, metadata: metadata(extras: ["orig=abd", "timesrc=network"]), fileHash: hash)
        XCTAssertNotEqual(sealA, sealB, "Changing the original's hash must change the seal")
        XCTAssertNotEqual(sealA, Sealer.seal(previous: Sealer.genesis, metadata: v1, fileHash: hash))
    }

    func testImportsAreNeverLive() {
        let capture = Capture(phase: .checkIn, kind: .photo)
        XCTAssertTrue(capture.capturedLive)
        capture.imported = true
        XCTAssertFalse(capture.capturedLive)
    }

    func testNetworkVerifiedNeedsNoRollback() {
        let capture = Capture(phase: .checkIn, kind: .photo)
        XCTAssertFalse(capture.timeIsNetworkVerified)
        capture.timeSourceRaw = TimeSource.network.rawValue
        XCTAssertTrue(capture.timeIsNetworkVerified)
        capture.clockRollbackDetected = true
        XCTAssertFalse(capture.timeIsNetworkVerified)
    }

    func testOriginalIsPreferredForExport() {
        let capture = Capture(phase: .checkIn, kind: .photo)
        capture.fileName = "abc-proof.jpg"
        XCTAssertEqual(capture.bestOriginalFileName, "abc-proof.jpg")
        capture.originalFileName = "abc-original.heic"
        XCTAssertEqual(capture.bestOriginalFileName, "abc-original.heic")
    }

    // MARK: Stays, deadlines, folders

    private func stay(name: String = "Beach House", guest: String = "", checkOutDaysAgo: Int) -> Stay {
        let calendar = Calendar.current
        let out = calendar.date(byAdding: .day, value: -checkOutDaysAgo, to: Date())!
        let checkIn = calendar.date(byAdding: .day, value: -3, to: out)!
        return Stay(name: name, type: .rental, role: .host, checkIn: checkIn, checkOut: out, guestLabel: guest)
    }

    func testClaimDeadlinesAreFourteenAndThirtyDays() {
        XCTAssertEqual(Stay.ClaimDeadline.guestWindow.rawValue, 14)
        XCTAssertEqual(Stay.ClaimDeadline.hostProtection.rawValue, 30)
    }

    func testBothDeadlinesOpenRightAfterCheckOut() {
        let open = stay(checkOutDaysAgo: 2).openDeadlines()
        XCTAssertEqual(open.map(\.deadline), [.guestWindow, .hostProtection])
        XCTAssertTrue(open.allSatisfy { $0.days > 0 })
        XCTAssertLessThan(open[0].days, open[1].days)
    }

    func testOnlyTheLongDeadlineIsOpenAfterThreeWeeks() {
        XCTAssertEqual(stay(checkOutDaysAgo: 21).openDeadlines().map(\.deadline), [.hostProtection])
    }

    func testNoDeadlineAfterFortyDays() {
        XCTAssertTrue(stay(checkOutDaysAgo: 40).openDeadlines().isEmpty)
    }

    func testExportFolderNameIsDateThenGuest() {
        var components = DateComponents()
        components.year = 2026; components.month = 12; components.day = 13; components.hour = 12
        let checkIn = Calendar(identifier: .gregorian).date(from: components)!
        let named = Stay(name: "Beach House", type: .rental, role: .host,
                         checkIn: checkIn, checkOut: checkIn.addingTimeInterval(86_400 * 2), guestLabel: " Ana / García ")
        XCTAssertEqual(named.exportFolderName, "2026-12-13_Ana-García")
        let unnamed = Stay(name: "Beach House", type: .rental, role: .host,
                           checkIn: checkIn, checkOut: checkIn.addingTimeInterval(86_400 * 2))
        XCTAssertEqual(unnamed.exportFolderName, "2026-12-13_Beach-House")
    }

    func testQuickTurnoverChecklistHasTheSevenAreas() {
        XCTAssertEqual(RoomTemplate.quickTurnover,
                       [.kitchen, .bathroom, .bedroom, .living, .floors, .appliances, .exterior])
    }

    func testCleanupReminderFiresAtNineOnTheChosenDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let checkOut = Date(timeIntervalSince1970: 1_800_000_000)
        let fire = ReminderScheduler.cleanupFireDate(checkOut: checkOut, days: 60, calendar: calendar)
        let expectedDay = calendar.date(byAdding: .day, value: 60, to: checkOut)!
        XCTAssertEqual(fire.map { calendar.component(.hour, from: $0) }, 9)
        XCTAssertEqual(fire.map { calendar.isDate($0, inSameDayAs: expectedDay) }, true)
        XCTAssertNil(ReminderScheduler.cleanupFireDate(checkOut: checkOut, days: 0, calendar: calendar))
    }

    // MARK: Export packet

    func testPacketFoldersAndFileNames() {
        XCTAssertEqual(ReportBuilder.phaseFolder(.checkIn), "Check-In (Before)")
        XCTAssertEqual(ReportBuilder.phaseFolder(.checkOut), "Check-Out (After)")
        XCTAssertEqual(ReportBuilder.safeComponent("Living / Area: 2", fallback: "Area"), "Living-Area-2")
        XCTAssertEqual(ReportBuilder.safeComponent("///", fallback: "Area"), "Area")

        let home = stay(name: "Beach House", guest: "Ana", checkOutDaysAgo: 1)
        let before = Capture(phase: .checkIn, kind: .photo)
        before.fileName = "a-proof.jpg"
        before.originalFileName = "a-original.HEIC"
        let after = Capture(phase: .checkOut, kind: .photo)
        after.fileName = "b-proof.jpg"
        let paths = ReportBuilder.packetPaths(stay: home, captures: [before, after])
        let folder = "Beach-House/" + home.exportFolderName
        XCTAssertEqual(paths[before.id], folder + "/Check-In (Before)/001_Area.heic")
        XCTAssertEqual(paths[after.id], folder + "/Check-Out (After)/002_Area.jpg")
    }

    func testElapsedLabel() {
        XCTAssertEqual(ReportBuilder.elapsedLabel(0), "0:00")
        XCTAssertEqual(ReportBuilder.elapsedLabel(18), "0:18")
        XCTAssertEqual(ReportBuilder.elapsedLabel(272), "4:32")
    }

    // MARK: Review prompt and paywall pre-selection

    func testReviewIsNeverAskedBeforeASuccess() {
        XCTAssertFalse(ReviewPrompt.shouldAsk(successes: 0, askedVersion: nil, currentVersion: "1.0.0"))
    }

    func testReviewIsAskedOncePerVersionAfterASuccess() {
        XCTAssertTrue(ReviewPrompt.shouldAsk(successes: 1, askedVersion: nil, currentVersion: "1.0.0"))
        XCTAssertFalse(ReviewPrompt.shouldAsk(successes: 5, askedVersion: "1.0.0", currentVersion: "1.0.0"))
        XCTAssertTrue(ReviewPrompt.shouldAsk(successes: 5, askedVersion: "1.0.0", currentVersion: "1.1.0"))
    }

    func testOnboardingAnswerPreselectsThePlan() {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: Plan.suggestedKey)
        defer { defaults.set(saved, forKey: Plan.suggestedKey) }
        defaults.removeObject(forKey: Plan.suggestedKey)
        XCTAssertNil(Plan.suggested)
        defaults.set(Plan.trio.rawValue, forKey: Plan.suggestedKey)
        XCTAssertEqual(Plan.suggested, .trio)
    }
}
