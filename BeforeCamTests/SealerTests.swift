import XCTest
@testable import BeforeCam

final class SealerTests: XCTestCase {
    private func sample(sequence: Int = 1) -> Sealer.Metadata {
        Sealer.Metadata(sequence: sequence,
                        phase: "checkIn",
                        kind: "photo",
                        capturedAt: Date(timeIntervalSince1970: 1_764_892_800),
                        systemUptime: 1234.5678,
                        timeZoneID: "Europe/Paris",
                        latitude: 48.858_37,
                        longitude: 2.294_481,
                        altitude: 35,
                        horizontalAccuracy: 4.2,
                        heading: 181.25,
                        deviceModel: "iPhone17,1",
                        systemVersion: "26.1",
                        appVersion: "1.0.0 (1)",
                        stayID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                        captureID: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)
    }

    func testSHA256KnownVector() {
        XCTAssertEqual(Sealer.sha256(Data("abc".utf8)),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testGenesisIs64Zeros() {
        XCTAssertEqual(Sealer.genesis.count, 64)
        XCTAssertTrue(Sealer.genesis.allSatisfy { $0 == "0" })
    }

    func testCanonicalFormIsStableAndLocaleIndependent() {
        let text = sample().canonical
        XCTAssertTrue(text.hasPrefix("v1\n"))
        XCTAssertTrue(text.contains("time=2025-12-05T00:00:00.000Z"))
        XCTAssertTrue(text.contains("uptime=1234.568"))
        XCTAssertTrue(text.contains("lat=48.858370"))
        XCTAssertTrue(text.contains("hdg=181.2") || text.contains("hdg=181.3"))
        // Numeric fields must use "." whatever the locale. (Other fields, like the
        // device model "iPhone17,1", may legitimately contain commas.)
        for line in text.split(separator: "\n") {
            let isNumeric = ["lat=", "lon=", "alt=", "acc=", "uptime=", "hdg="].contains { line.hasPrefix($0) }
            if isNumeric {
                XCTAssertFalse(line.contains(","), "Decimal separators must never be localized: \(line)")
            }
        }
    }

    func testMissingValuesUseDash() {
        var meta = sample()
        meta.latitude = nil
        meta.heading = nil
        XCTAssertTrue(meta.canonical.contains("lat=-"))
        XCTAssertTrue(meta.canonical.contains("hdg=-"))
    }

    func testSealIsDeterministic() {
        let a = Sealer.seal(previous: Sealer.genesis, metadata: sample(), fileHash: String(repeating: "a", count: 64))
        let b = Sealer.seal(previous: Sealer.genesis, metadata: sample(), fileHash: String(repeating: "a", count: 64))
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 64)
    }

    func testAnyChangeBreaksTheSeal() {
        let hash = String(repeating: "a", count: 64)
        let base = Sealer.seal(previous: Sealer.genesis, metadata: sample(), fileHash: hash)

        var moved = sample()
        moved.latitude = 48.9
        XCTAssertNotEqual(base, Sealer.seal(previous: Sealer.genesis, metadata: moved, fileHash: hash))

        XCTAssertNotEqual(base, Sealer.seal(previous: Sealer.genesis, metadata: sample(), fileHash: String(repeating: "b", count: 64)))

        let other = Sealer.seal(previous: String(repeating: "f", count: 64), metadata: sample(), fileHash: hash)
        XCTAssertNotEqual(base, other)
    }

    func testChainLinksEachSealToThePreviousOne() {
        let first = Sealer.seal(previous: Sealer.genesis, metadata: sample(sequence: 1), fileHash: String(repeating: "1", count: 64))
        let second = Sealer.seal(previous: first, metadata: sample(sequence: 2), fileHash: String(repeating: "2", count: 64))
        let reordered = Sealer.seal(previous: Sealer.genesis, metadata: sample(sequence: 2), fileHash: String(repeating: "2", count: 64))
        XCTAssertNotEqual(second, reordered)
    }

    func testFileHashMatchesInMemoryHash() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let data = Data((0..<3_000_000).map { UInt8($0 % 251) })
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try Sealer.sha256(fileAt: url), Sealer.sha256(data))
    }
}
