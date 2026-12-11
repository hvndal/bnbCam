import AVFoundation
import Foundation
import UIKit

/// Options chosen on the Export screen.
struct ExportOptions {
    enum Preset: String, CaseIterable, Identifiable {
        case airbnb, booking, vrbo, deposit
        var id: String { rawValue }
        var titleKey: String {
            switch self {
            case .airbnb: "export.preset.airbnb"
            case .booking: "Booking.com"
            case .vrbo: "Vrbo"
            case .deposit: "export.preset.deposit"
            }
        }
    }

    var preset: Preset = .airbnb
    var phases: Set<Phase> = Set(Phase.allCases)
    var perPhotoLog = true
    var videosAsLinks = true
    var burnInStamp = true
}

/// Builds the evidence pack: a PDF report, a manifest and the original files.
@MainActor
enum ReportBuilder {
    struct Output {
        let folder: URL
        let pdf: URL
        let manifest: URL
        let zip: URL?
    }

    static func build(stay: Stay, options: ExportOptions) throws -> Output {
        let fm = FileManager.default
        let stamp = Formatters.stamp(Date(), timeZoneID: "UTC").replacingOccurrences(of: ":", with: "-")
        let safeName = stay.name.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let baseName = "BeforeCam-\(safeName.isEmpty ? "Stay" : safeName)-\(stamp.prefix(10))"
        let folder = ReportLibrary.directory.appendingPathComponent(baseName + "-" + UUID().uuidString.prefix(4), isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)

        let captures = stay.captures
            .filter { options.phases.contains($0.phase) }
            .sorted { ($0.phase.order, $0.room?.order ?? 0, $0.capturedAt) < ($1.phase.order, $1.room?.order ?? 0, $1.capturedAt) }

        // Copy the untouched originals.
        let originals = folder.appendingPathComponent("originals", isDirectory: true)
        try fm.createDirectory(at: originals, withIntermediateDirectories: true)
        for capture in captures where capture.kind == .photo || options.videosAsLinks {
            let source = capture.fileURL
            if fm.fileExists(atPath: source.path) {
                try? fm.copyItem(at: source, to: originals.appendingPathComponent(capture.fileName))
            }
        }

        let manifest = folder.appendingPathComponent("manifest.json")
        try Manifest.make(stay: stay, captures: captures).write(to: manifest, options: .atomic)

        let pdf = folder.appendingPathComponent(baseName + ".pdf")
        try renderPDF(stay: stay, captures: captures, options: options).write(to: pdf, options: .atomic)

        var zip: URL?
        if let temp = try? zipFolder(folder, name: baseName) {
            let destination = folder.appendingPathComponent(baseName + ".zip")
            if (try? fm.moveItem(at: temp, to: destination)) != nil { zip = destination }
        }
        return Output(folder: folder, pdf: pdf, manifest: manifest, zip: zip)
    }

    /// Zips a folder with the system's built-in archiver (no third-party code).
    static func zipFolder(_ folder: URL, name: String) throws -> URL {
        var result: Result<URL, Error> = .failure(CocoaError(.fileWriteUnknown))
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: [.forUploading], error: &coordinationError) { zipped in
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".zip")
            try? FileManager.default.removeItem(at: destination)
            do {
                try FileManager.default.copyItem(at: zipped, to: destination)
                result = .success(destination)
            } catch {
                result = .failure(error)
            }
        }
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    // MARK: - PDF

    private static let usesLetter: Bool = {
        let region = Locale.current.region?.identifier ?? "US"
        return ["US", "CA", "MX", "PH", "CL", "CO", "VE"].contains(region)
    }()

    static func renderPDF(stay: Stay, captures: [Capture], options: ExportOptions) -> Data {
        let page = usesLetter ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator as String: DeviceInfo.appVersion,
            kCGPDFContextTitle as String: "\(L("export.report.title")): \(stay.name)",
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: format)
        let chainCheck = Sealer.verifyChain(of: stay)

        return renderer.pdfData { context in
            var y: CGFloat = margin
            let width = page.width - margin * 2

            func newPage() {
                context.beginPage()
                y = margin
                footer()
            }

            func footer() {
                let text = "BeforeCam · \(stay.name)"
                draw(text, font: .systemFont(ofSize: 8), color: .secondaryLabel,
                     in: CGRect(x: margin, y: page.height - 28, width: width, height: 12))
            }

            func ensure(_ height: CGFloat) {
                if y + height > page.height - 48 { newPage() }
            }

            @discardableResult
            func text(_ string: String, font: UIFont, color: UIColor = .label, spacing: CGFloat = 6) -> CGFloat {
                let height = measure(string, font: font, width: width)
                ensure(height)
                draw(string, font: font, color: color, in: CGRect(x: margin, y: y, width: width, height: height))
                y += height + spacing
                return height
            }

            // Cover
            newPage()
            text(L("export.report.title"), font: .systemFont(ofSize: 28, weight: .bold))
            text(stay.name, font: .systemFont(ofSize: 18, weight: .semibold), spacing: 4)
            text("\(L(stay.type.labelKey)) · \(L(stay.role.labelKey)) · \(Formatters.dateRange(stay.checkIn, stay.checkOut))",
                 font: .systemFont(ofSize: 12), color: .secondaryLabel, spacing: 16)

            let sealedCount = captures.filter { !$0.imported }.count
            let importedCount = captures.filter(\.imported).count
            let summary = [
                "\(L("report.items")): \(captures.count)",
                "\(L("seal.sealedOnDevice")): \(sealedCount)",
                "\(L("seal.imported")): \(importedCount)",
                "\(L("report.chain")): \(chainCheck == .valid ? L("seal.verified") : L("seal.broken"))",
                "\(L("report.generated")): \(Formatters.dateTime.string(from: Date()))",
            ].joined(separator: "\n")
            text(summary, font: .systemFont(ofSize: 11), spacing: 16)
            text(L("report.howToVerify"), font: .systemFont(ofSize: 9), color: .secondaryLabel, spacing: 20)

            // Photos, grouped by phase and room
            var currentHeader = ""
            for capture in captures {
                let header = "\(L(capture.phase.labelKey)) · \(capture.room?.displayName ?? "")"
                if header != currentHeader {
                    currentHeader = header
                    ensure(80)
                    y += 6
                    text(header, font: .systemFont(ofSize: 15, weight: .semibold), spacing: 8)
                }

                let image = thumbnail(for: capture, maxSide: 900)
                let imageHeight: CGFloat = image.map { min(320, width * $0.size.height / max($0.size.width, 1)) } ?? 0
                ensure(imageHeight + 70)
                if let image {
                    let imageWidth = min(width, imageHeight * image.size.width / max(image.size.height, 1))
                    let rect = CGRect(x: margin, y: y, width: imageWidth, height: imageHeight)
                    image.draw(in: rect)
                    let alreadyStamped = (capture.kind == .photo) && ForensicImagePackager.inspect(fileURL: capture.fileURL).hasVisualStamp
                    if options.burnInStamp && !alreadyStamped { drawStamp(for: capture, in: rect) }
                    if capture.kind == .video {
                        let badge = UIImage(systemName: "play.circle.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
                        badge?.draw(in: CGRect(x: rect.midX - 24, y: rect.midY - 24, width: 48, height: 48))
                    }
                    y += imageHeight + 6
                }

                var lines: [String] = []
                let status = capture.imported ? L("seal.imported") : (Sealer.verify(capture) == .valid ? L("seal.sealed") : L("seal.broken"))
                lines.append("\(L("meta.captured")): \(Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID)) · \(status)")
                if let lat = capture.latitude, let lon = capture.longitude {
                    var location = "\(L("meta.location")): \(Formatters.coordinate(lat, lon))"
                    if let accuracy = capture.horizontalAccuracy { location += String(format: " ±%.0f m", locale: Locale(identifier: "en_US_POSIX"), accuracy) }
                    if let heading = capture.heading { location += " · \(L("meta.heading")): \(Formatters.heading(heading))" }
                    lines.append(location)
                }
                if capture.newDamage { lines.append("⚠︎ \(L("compare.newDamage"))") }
                if !capture.note.isEmpty { lines.append(capture.note) }
                if capture.kind == .video { lines.append("\(L("capture.video")): originals/\(capture.fileName)") }
                text(lines.joined(separator: "\n"), font: .systemFont(ofSize: 9.5), color: .label, spacing: 14)
            }

            // Evidence log
            if options.perPhotoLog {
                newPage()
                text(L("export.perPhotoLog"), font: .systemFont(ofSize: 18, weight: .bold), spacing: 10)
                for capture in captures {
                    let entry = [
                        "#\(capture.sequence) · \(L(capture.phase.labelKey)) · \(capture.room?.displayName ?? "") · \(capture.fileName)",
                        "\(L("meta.hash")) SHA-256: \(capture.fileHash)",
                        capture.imported ? L("seal.imported") : "Seal: \(capture.seal)",
                        "\(L("meta.device")): \(capture.deviceModel) · \(capture.systemVersion) · \(capture.appVersion)",
                    ].joined(separator: "\n")
                    text(entry, font: .monospacedSystemFont(ofSize: 7, weight: .regular), color: .label, spacing: 8)
                }
            }
        }
    }

    private static func drawStamp(for capture: Capture, in rect: CGRect) {
        var parts = [Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID)]
        if let lat = capture.latitude, let lon = capture.longitude { parts.append(Formatters.coordinate(lat, lon)) }
        let string = parts.joined(separator: "  ")
        let font = UIFont.monospacedSystemFont(ofSize: 8, weight: .medium)
        let size = (string as NSString).size(withAttributes: [.font: font])
        let box = CGRect(x: rect.minX + 6, y: rect.maxY - size.height - 10, width: size.width + 10, height: size.height + 4)
        UIColor.black.withAlphaComponent(0.55).setFill()
        UIBezierPath(roundedRect: box, cornerRadius: 3).fill()
        (string as NSString).draw(at: CGPoint(x: box.minX + 5, y: box.minY + 2),
                                  withAttributes: [.font: font, .foregroundColor: UIColor(hex: 0xF2A900)])
    }

    nonisolated private static func measure(_ string: String, font: UIFont, width: CGFloat) -> CGFloat {
        let rect = (string as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                     options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                     attributes: [.font: font], context: nil)
        return ceil(rect.height)
    }

    nonisolated private static func draw(_ string: String, font: UIFont, color: UIColor, in rect: CGRect) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        style.baseWritingDirection = .natural
        style.alignment = .natural
        (string as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading],
                                  attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style], context: nil)
    }

    static func thumbnail(for capture: Capture, maxSide: CGFloat) -> UIImage? {
        Thumbnails.image(for: capture, maxPixel: maxSide)
    }
}

extension Phase {
    var order: Int {
        switch self {
        case .checkIn: 0
        case .incident: 1
        case .checkOut: 2
        }
    }
}

/// Machine-readable list of every file and seal. Keys are always English.
enum Manifest {
    static func make(stay: Stay, captures: [Capture]) throws -> Data {
        let items: [[String: Any]] = captures.map { capture in
            var item: [String: Any] = [
                "file": "originals/\(capture.fileName)",
                "kind": capture.kindRaw,
                "phase": capture.phaseRaw,
                "room": capture.room?.templateKey ?? capture.room?.customName ?? "",
                "sha256": capture.fileHash,
                "bytes": capture.byteCount,
                "captured_at": Sealer.iso8601.string(from: capture.capturedAt),
                "time_zone": capture.timeZoneID,
                "imported": capture.imported,
                "new_damage": capture.newDamage,
                "device": capture.deviceModel,
                "os": capture.systemVersion,
                "app": capture.appVersion,
            ]
            if !capture.imported {
                item["sequence"] = capture.sequence
                item["previous_seal"] = capture.previousSeal
                item["seal"] = capture.seal
                item["seal_input"] = Sealer.metadata(for: capture, stayID: stay.id).canonical
            }
            if let lat = capture.latitude { item["latitude"] = lat }
            if let lon = capture.longitude { item["longitude"] = lon }
            if let accuracy = capture.horizontalAccuracy { item["accuracy_m"] = accuracy }
            if let heading = capture.heading { item["heading_deg"] = heading }
            if capture.kind == .photo {
                let inspected = ForensicImagePackager.inspect(fileURL: capture.fileURL)
                if let proof = inspected.proof {
                    item["raw_sensor_sha256"] = proof.rawSensorSHA256
                    item["hardware_backed_key"] = proof.hardwareBackedKey
                    item["hardware_signature_verified"] = inspected.signatureValid
                    item["hardware_signature_der_b64"] = proof.signatureDER
                    item["hardware_pubkey_x963_b64"] = proof.publicKeyX963
                    if let addr = proof.address { item["address"] = addr }
                    if !proof.optics.conciseLine.isEmpty { item["optics"] = proof.optics.conciseLine }
                }
            }
            return item
        }
        let root: [String: Any] = [
            "format": "beforecam-manifest/1",
            "seal_algorithm": "seal = SHA-256(previous_seal + '\\n' + seal_input + '\\n' + sha256)",
            "genesis": Sealer.genesis,
            "stay": [
                "id": stay.id.uuidString,
                "name": stay.name,
                "type": stay.typeRaw,
                "role": stay.roleRaw,
                "check_in": Sealer.iso8601.string(from: stay.checkIn),
                "check_out": Sealer.iso8601.string(from: stay.checkOut),
            ],
            "generated_at": Sealer.iso8601.string(from: Date()),
            "generator": DeviceInfo.appVersion,
            "items": items,
        ]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }
}

/// Exported reports, kept in the app's Documents folder so they also show in the Files app.
enum ReportLibrary {
    static var directory: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Reports", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    struct Item: Identifiable, Hashable {
        let url: URL
        let created: Date
        var id: URL { url }
        var name: String { url.deletingPathExtension().lastPathComponent }
        var zip: URL? {
            let candidate = url.deletingPathExtension().appendingPathExtension("zip")
            return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
        }
    }

    static func items() -> [Item] {
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]) else { return [] }
        return folders.compactMap { folder -> Item? in
            guard let pdf = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "pdf" }) else { return nil }
            let created = (try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return Item(url: pdf, created: created)
        }
        .sorted { $0.created > $1.created }
    }

    static func delete(_ item: Item) {
        try? FileManager.default.removeItem(at: item.url.deletingLastPathComponent())
    }
}
