import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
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
        var badgeLabel: String {
            switch self {
            case .airbnb: "AIRBNB CLAIM"
            case .booking: "BOOKING.COM"
            case .vrbo: "VRBO CLAIM"
            case .deposit: "DEPOSIT DISPUTE"
            }
        }
    }

    var preset: Preset = .airbnb
    var phases: Set<Phase> = Set(Phase.allCases)
    var perPhotoLog = true
    var videosAsLinks = true
    var burnInStamp = true
    var inspectorName: String = ""
}

/// Builds the evidence pack: an executive forensic PDF report with QR verification certificate,
/// a machine-readable JSON manifest, and all untouched original files.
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

        // Copy the untouched originals (which already embed EXIF/IPTC/GPS + Secure Enclave signature).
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

    // MARK: - Executive Forensic PDF

    private static let usesLetter: Bool = {
        let region = Locale.current.region?.identifier ?? "US"
        return ["US", "CA", "MX", "PH", "CL", "CO", "VE"].contains(region)
    }()

    static func renderPDF(stay: Stay, captures: [Capture], options: ExportOptions) -> Data {
        let page = usesLetter ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 38
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator as String: DeviceInfo.appVersion,
            kCGPDFContextTitle as String: "\(L("export.report.title")): \(stay.name)",
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: format)
        let chainCheck = Sealer.verifyChain(of: stay)
        let nowUTC = Sealer.iso8601.string(from: Date())
        let tipSeal = stay.chain.last?.seal ?? Sealer.genesis

        // Pre-inspect photos once for hardware signature stats & log appendix
        var inspections: [UUID: ForensicImagePackager.InspectionResult] = [:]
        for c in captures where c.kind == .photo {
            inspections[c.id] = ForensicImagePackager.inspect(fileURL: c.fileURL)
        }
        let hwSignedCount = captures.filter { inspections[$0.id]?.signatureValid == true }.count

        return renderer.pdfData { context in
            var y: CGFloat = margin
            let width = page.width - margin * 2
            var pageNumber = 0

            func newPage() {
                pageNumber += 1
                context.beginPage()
                y = margin
                footer()
            }

            func footer() {
                let inspector = options.inspectorName.trimmingCharacters(in: .whitespacesAndNewlines)
                let left = "BeforeCam · \(stay.name)" + (inspector.isEmpty ? "" : " · \(inspector)")
                let right = "Page \(pageNumber) · SHA-256 Chain"
                draw(left, font: .systemFont(ofSize: 8), color: .secondaryLabel,
                     in: CGRect(x: margin, y: page.height - 26, width: width * 0.72, height: 12))
                drawRight(right, font: .monospacedSystemFont(ofSize: 7.5, weight: .regular), color: .secondaryLabel,
                          in: CGRect(x: margin + width * 0.72, y: page.height - 26, width: width * 0.28, height: 12))
            }

            func ensure(_ height: CGFloat) {
                if y + height > page.height - 46 { newPage() }
            }

            @discardableResult
            func text(_ string: String, font: UIFont, color: UIColor = .label, spacing: CGFloat = 6) -> CGFloat {
                let height = measure(string, font: font, width: width)
                ensure(height)
                draw(string, font: font, color: color, in: CGRect(x: margin, y: y, width: width, height: height))
                y += height + spacing
                return height
            }

            // MARK: Page 1 — Cobalt Branded Banner
            newPage()

            let inspector = options.inspectorName.trimmingCharacters(in: .whitespacesAndNewlines)
            let bannerHeight: CGFloat = inspector.isEmpty ? 94 : 112
            let bannerRect = CGRect(x: margin, y: y, width: width, height: bannerHeight)
            UIColor(hex: 0x2D5BFF).setFill()
            UIBezierPath(roundedRect: bannerRect, cornerRadius: 12).fill()

            draw(
                "BEFORECAM · FORENSIC CONDITION REPORT   |   \(options.preset.badgeLabel)",
                font: .monospacedSystemFont(ofSize: 8.5, weight: .bold),
                color: UIColor.white.withAlphaComponent(0.86),
                in: CGRect(x: margin + 16, y: y + 14, width: width - 32, height: 14)
            )
            draw(
                stay.name,
                font: .systemFont(ofSize: 22, weight: .bold),
                color: .white,
                in: CGRect(x: margin + 16, y: y + 32, width: width - 32, height: 28)
            )
            let metaSubtitle = "\(L(stay.type.labelKey)) · \(L(stay.role.labelKey)) · \(stay.scope.title) · \(Formatters.dateRange(stay.checkIn, stay.checkOut))"
            draw(
                metaSubtitle,
                font: .systemFont(ofSize: 10.5, weight: .medium),
                color: UIColor.white.withAlphaComponent(0.92),
                in: CGRect(x: margin + 16, y: y + 64, width: width - 32, height: 16)
            )
            if !inspector.isEmpty {
                draw(
                    "Prepared by: \(inspector)",
                    font: .systemFont(ofSize: 10, weight: .semibold),
                    color: UIColor.white.withAlphaComponent(0.88),
                    in: CGRect(x: margin + 16, y: y + 83, width: width - 32, height: 16)
                )
            }
            y += bannerHeight + 14

            // MARK: Verification Certificate Box + QR Code
            let sealedCount = captures.filter { !$0.imported }.count
            let importedCount = captures.filter(\.imported).count
            let chainOK = (chainCheck == .valid)

            let certHeight: CGFloat = 112
            let certRect = CGRect(x: margin, y: y, width: width, height: certHeight)
            (chainOK ? UIColor(hex: 0xF1FBF5) : UIColor(hex: 0xFFF2F2)).setFill()
            let certPath = UIBezierPath(roundedRect: certRect, cornerRadius: 10)
            certPath.fill()
            (chainOK ? UIColor(hex: 0x12A15A) : UIColor(hex: 0xE5322D)).setStroke()
            certPath.lineWidth = 1.2
            certPath.stroke()

            let certBadge = chainOK ? "CRYPTOGRAPHIC CHAIN VERIFIED" : "CHAIN INTEGRITY WARNING"
            draw(
                certBadge,
                font: .systemFont(ofSize: 10.5, weight: .bold),
                color: chainOK ? UIColor(hex: 0x12A15A) : UIColor(hex: 0xE5322D),
                in: CGRect(x: margin + 14, y: y + 12, width: width - 120, height: 15)
            )

            let certLines = [
                "\(L("report.items")): \(captures.count)  (\(L("seal.sealed")): \(sealedCount), \(L("seal.imported")): \(importedCount))",
                "Hardware Signatures: \(hwSignedCount) ECDSA P-256 verified",
                "Chain Tip: \(String(tipSeal.prefix(16)))…\(String(tipSeal.suffix(8)))",
                "Generated UTC: \(nowUTC)"
            ].joined(separator: "\n")
            draw(
                certLines,
                font: .monospacedSystemFont(ofSize: 8.5, weight: .regular),
                color: .label,
                in: CGRect(x: margin + 14, y: y + 32, width: width - 122, height: 70)
            )

            let qrPayload = "BEFORECAM|stay=\(stay.id.uuidString)|chain=\(tipSeal.prefix(16))|items=\(captures.count)|utc=\(nowUTC)"
            if let qr = makeQRImage(from: qrPayload) {
                let qrSize: CGFloat = 84
                qr.draw(in: CGRect(x: certRect.maxX - qrSize - 14, y: y + 14, width: qrSize, height: qrSize))
            }
            y += certHeight + 12

            text(L("report.howToVerify"), font: .systemFont(ofSize: 8.5), color: .secondaryLabel, spacing: 14)

            // MARK: Flagged Damage Summary Card (Upfront for Claims)
            let flagged = captures.filter(\.newDamage)
            if !flagged.isEmpty {
                let itemsText = flagged.map { item -> String in
                    let roomTitle = item.room?.displayName ?? "Area"
                    let note = item.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    let timeStr = Formatters.stamp(item.capturedAt, timeZoneID: item.timeZoneID)
                    return "• \(roomTitle) (\(L(item.phase.labelKey))) · \(timeStr)" + (note.isEmpty ? "" : "\n  Note: \(note)")
                }.joined(separator: "\n")

                let bodyHeight = measure(itemsText, font: .systemFont(ofSize: 9.5), width: width - 28)
                let boxHeight = 32 + bodyHeight + 12
                ensure(boxHeight + 12)
                let dmgRect = CGRect(x: margin, y: y, width: width, height: boxHeight)
                UIColor(hex: 0xFFF3F3).setFill()
                let dmgPath = UIBezierPath(roundedRect: dmgRect, cornerRadius: 10)
                dmgPath.fill()
                UIColor(hex: 0xE5322D).setStroke()
                dmgPath.lineWidth = 1.2
                dmgPath.stroke()

                draw(
                    "⚠︎ FLAGGED DAMAGE SUMMARY (\(flagged.count) ITEM\(flagged.count == 1 ? "" : "S"))",
                    font: .systemFont(ofSize: 10, weight: .bold),
                    color: UIColor(hex: 0xE5322D),
                    in: CGRect(x: margin + 14, y: y + 10, width: width - 28, height: 16)
                )
                draw(
                    itemsText,
                    font: .systemFont(ofSize: 9.5),
                    color: .label,
                    in: CGRect(x: margin + 14, y: y + 29, width: width - 28, height: bodyHeight + 2)
                )
                y += boxHeight + 16
            }

            // MARK: Paired Room-by-Room Visual Evidence
            let orderedRooms = stay.orderedRooms
            let orphanCaptures = captures.filter { $0.room == nil }

            for room in orderedRooms {
                let roomCaptures = captures.filter { $0.room?.id == room.id }
                guard !roomCaptures.isEmpty else { continue }

                ensure(70)
                y += 4
                let catTag = room.category == .other ? "OTHER AREA" : "CORE ROOM"
                text("\(room.displayName)   ·   \(catTag)", font: .systemFont(ofSize: 14, weight: .bold), color: UIColor(hex: 0x0B0D12), spacing: 8)

                let befores = roomCaptures.filter { $0.phase == .checkIn }
                let afters = roomCaptures.filter { $0.phase == .checkOut || $0.phase == .incident }

                if !befores.isEmpty && !afters.isEmpty {
                    let pairCount = min(befores.count, afters.count)
                    for idx in 0..<pairCount {
                        drawPairedRow(
                            before: befores[idx],
                            after: afters[idx],
                            options: options,
                            width: width,
                            margin: margin,
                            currentY: { y }, advance: { y += $0 },
                            ensure: ensure
                        )
                    }
                    for extra in befores.dropFirst(pairCount) + afters.dropFirst(pairCount) {
                        drawSingleCapture(extra, options: options, inspection: inspections[extra.id], width: width, margin: margin, currentY: { y }, advance: { y += $0 }, ensure: ensure, text: text)
                    }
                } else {
                    for cap in roomCaptures {
                        drawSingleCapture(cap, options: options, inspection: inspections[cap.id], width: width, margin: margin, currentY: { y }, advance: { y += $0 }, ensure: ensure, text: text)
                    }
                }
            }

            if !orphanCaptures.isEmpty {
                ensure(60)
                text("Additional Captures", font: .systemFont(ofSize: 14, weight: .bold), spacing: 8)
                for cap in orphanCaptures {
                    drawSingleCapture(cap, options: options, inspection: inspections[cap.id], width: width, margin: margin, currentY: { y }, advance: { y += $0 }, ensure: ensure, text: text)
                }
            }

            // MARK: Per-Photo Forensic Log Appendix
            if options.perPhotoLog && !captures.isEmpty {
                newPage()
                text(L("export.perPhotoLog"), font: .systemFont(ofSize: 18, weight: .bold), spacing: 10)
                for capture in captures {
                    let inspected = inspections[capture.id]
                    var logLines: [String] = [
                        "#\(capture.sequence) · \(L(capture.phase.labelKey)) · \(capture.room?.displayName ?? "-") · \(capture.fileName)",
                        "\(L("meta.hash")) SHA-256: \(capture.fileHash)",
                    ]
                    if let proof = inspected?.proof {
                        logLines.append("Raw Sensor SHA-256: \(proof.rawSensorSHA256)")
                        let sigStatus = (inspected?.signatureValid == true) ? "VERIFIED" : "UNVERIFIED"
                        logLines.append("Hardware ECDSA P-256 (\(proof.hardwareBackedKey ? "Secure Enclave" : "Device Key")): \(sigStatus)")
                        if let addr = proof.address { logLines.append("Address: \(addr)") }
                        if !proof.optics.conciseLine.isEmpty { logLines.append("Optics: \(proof.optics.conciseLine)") }
                    }
                    logLines.append(capture.imported ? L("seal.imported") : "Seal: \(capture.seal)")
                    logLines.append("\(L("meta.device")): \(capture.deviceModel) · \(capture.systemVersion) · \(capture.appVersion)")
                    text(logLines.joined(separator: "\n"), font: .monospacedSystemFont(ofSize: 7, weight: .regular), color: .label, spacing: 9)
                }
            }
        }
    }

    private static func drawPairedRow(
        before: Capture,
        after: Capture,
        options: ExportOptions,
        width: CGFloat,
        margin: CGFloat,
        currentY: () -> CGFloat,
        advance: (CGFloat) -> Void,
        ensure: (CGFloat) -> Void
    ) {
        let gap: CGFloat = 12
        let colW = (width - gap) / 2
        let imgH: CGFloat = 185
        let captionH: CGFloat = 52
        ensure(imgH + captionH + 10)
        // Read the cursor only after `ensure`, which may have started a new page.
        let y = currentY()

        let pairs: [(Capture, CGRect)] = [
            (before, CGRect(x: margin, y: y, width: colW, height: imgH)),
            (after, CGRect(x: margin + colW + gap, y: y, width: colW, height: imgH))
        ]

        for (cap, rect) in pairs {
            UIColor.secondarySystemBackground.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: 6).fill()
            if let image = thumbnail(for: cap, maxSide: 700) {
                let aspect = image.size.width / max(image.size.height, 1)
                var drawRect = rect
                if aspect > rect.width / rect.height {
                    let h = rect.width / aspect
                    drawRect = CGRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h)
                } else {
                    let w = rect.height * aspect
                    drawRect = CGRect(x: rect.midX - w / 2, y: rect.minY, width: w, height: rect.height)
                }
                image.draw(in: drawRect)
                let alreadyStamped = (cap.kind == .photo) && ForensicImagePackager.inspect(fileURL: cap.fileURL).hasVisualStamp
                if options.burnInStamp && !alreadyStamped { drawStamp(for: cap, in: drawRect) }
            }
            let badgeColor = cap.phase == .checkIn ? UIColor(hex: 0x12A15A) : UIColor(hex: 0x2D5BFF)
            let labelY = rect.maxY + 4
            draw(
                "\(L(cap.phase.labelKey).uppercased()) · #\(cap.sequence)",
                font: .systemFont(ofSize: 8.5, weight: .bold),
                color: badgeColor,
                in: CGRect(x: rect.minX, y: labelY, width: colW, height: 12)
            )
            var sub = Formatters.stamp(cap.capturedAt, timeZoneID: cap.timeZoneID)
            if cap.newDamage { sub += "\n⚠︎ \(L("compare.newDamage"))" }
            if !cap.note.isEmpty { sub += "\n\(cap.note)" }
            draw(
                sub,
                font: .systemFont(ofSize: 8),
                color: cap.newDamage ? UIColor(hex: 0xE5322D) : .secondaryLabel,
                in: CGRect(x: rect.minX, y: labelY + 13, width: colW, height: 34)
            )
        }

        advance(imgH + captionH + 10)
    }

    private static func drawSingleCapture(
        _ capture: Capture,
        options: ExportOptions,
        inspection: ForensicImagePackager.InspectionResult?,
        width: CGFloat,
        margin: CGFloat,
        currentY: () -> CGFloat,
        advance: (CGFloat) -> Void,
        ensure: (CGFloat) -> Void,
        text: (String, UIFont, UIColor, CGFloat) -> CGFloat
    ) {
        let image = thumbnail(for: capture, maxSide: 900)
        let imageHeight: CGFloat = image.map { min(290, width * $0.size.height / max($0.size.width, 1)) } ?? 0
        ensure(imageHeight + 70)
        if let image {
            let imageWidth = min(width, imageHeight * image.size.width / max(image.size.height, 1))
            let rect = CGRect(x: margin, y: currentY(), width: imageWidth, height: imageHeight)
            image.draw(in: rect)
            let alreadyStamped = (capture.kind == .photo) && (inspection?.hasVisualStamp ?? false)
            if options.burnInStamp && !alreadyStamped { drawStamp(for: capture, in: rect) }
            if capture.kind == .video {
                let badge = UIImage(systemName: "play.circle.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
                badge?.draw(in: CGRect(x: rect.midX - 24, y: rect.midY - 24, width: 48, height: 48))
            }
            advance(imageHeight + 6)
        }

        var lines: [String] = []
        let status = capture.imported ? L("seal.imported") : (Sealer.verify(capture) == .valid ? L("seal.sealed") : L("seal.broken"))
        lines.append("\(L(capture.phase.labelKey)) · \(L("meta.captured")): \(Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID)) · \(status)")
        if let addr = inspection?.proof?.address, !addr.isEmpty {
            lines.append("Address: \(addr)")
        }
        if let lat = capture.latitude, let lon = capture.longitude {
            var location = "\(L("meta.location")): \(Formatters.coordinateDMS(lat, lon))"
            if let accuracy = capture.horizontalAccuracy { location += String(format: " ±%.0f m", locale: Locale(identifier: "en_US_POSIX"), accuracy) }
            if let heading = capture.heading { location += " · \(L("meta.heading")): \(Formatters.heading(heading))" }
            lines.append(location)
        }
        if let optics = inspection?.optics.conciseLine, !optics.isEmpty {
            lines.append("Optics: \(optics)")
        }
        if capture.newDamage { lines.append("⚠︎ \(L("compare.newDamage"))") }
        if !capture.note.isEmpty { lines.append(capture.note) }
        if capture.kind == .video { lines.append("\(L("capture.video")): originals/\(capture.fileName)") }
        _ = text(lines.joined(separator: "\n"), .systemFont(ofSize: 9), .label, 14)
    }

    private static func makeQRImage(from string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cg)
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

    nonisolated private static func drawRight(_ string: String, font: UIFont, color: UIColor, in rect: CGRect) {
        let style = NSMutableParagraphStyle()
        style.alignment = .right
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
                "category": capture.room?.category.rawValue ?? "core",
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
                "scope": stay.scopeRaw,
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
