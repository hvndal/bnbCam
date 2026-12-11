import CoreLocation
import UIKit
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

    func testForensicImagePackagerEmbedsRealMetadataAndVerifiableSignature() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600))
        let img = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        }
        let rawJPEG = try XCTUnwrap(img.jpegData(compressionQuality: 0.9))
        let loc = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 51.04473, longitude: -114.07188),
            altitude: 1048.0,
            horizontalAccuracy: 4.5,
            verticalAccuracy: 3.0,
            timestamp: Date(timeIntervalSince1970: 1_765_480_000)
        )

        let packaged = ForensicImagePackager.packagePhoto(
            ForensicImagePackager.CaptureInput(
                rawPhotoData: rawJPEG,
                stayID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                stayName: "Calgary Loft",
                captureID: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                sequence: 1,
                phaseRaw: "checkIn",
                phaseDisplay: "Check-in",
                roomDisplay: "Living room",
                capturedAt: Date(timeIntervalSince1970: 1_765_480_000),
                systemUptime: 9876.543,
                timeZoneID: "America/Edmonton",
                location: loc,
                address: "123 Main St, Calgary, AB, CA",
                headingDegrees: 214.0,
                deviceModelID: "iPhone17,1",
                deviceMarketingName: "iPhone 16 Pro",
                systemVersion: "iOS 26.2",
                appVersion: "BeforeCam 1.0.0 (1)",
                previousSeal: Sealer.genesis,
                burnInStamp: true
            )
        )

        let inspected = ForensicImagePackager.inspect(data: packaged.data)
        let proof = try XCTUnwrap(inspected.proof)
        XCTAssertTrue(inspected.signatureValid)
        XCTAssertTrue(inspected.hasVisualStamp)
        XCTAssertEqual(proof.rawSensorSHA256, Sealer.sha256(rawJPEG))
        XCTAssertEqual(proof.address, "123 Main St, Calgary, AB, CA")
        XCTAssertEqual(proof.deviceMarketingName, "iPhone 16 Pro")
        XCTAssertEqual(proof.sequence, 1)

        // Forging even one byte of the signing payload must fail ECDSA verification
        var forgedPayload = proof.canonicalSigningPayload
        forgedPayload.append(0x20)
        XCTAssertFalse(SecureEnclaveSigner.verify(
            payload: forgedPayload,
            publicKeyX963Base64: proof.publicKeyX963,
            signatureDERBase64: proof.signatureDER
        ))
    }
}
