import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit

/// Options chosen on the Export screen.
struct ExportOptions {
    /// Case names are kept from earlier builds so saved choices still load.
    /// The titles are generic on purpose: no booking platform is named anywhere in the app or the report.
    enum Preset: String, CaseIterable, Identifiable {
        case airbnb, booking, vrbo, deposit
        var id: String { rawValue }
        var titleKey: String {
            switch self {
            case .airbnb: "export.preset.host"
            case .booking: "export.preset.platform"
            case .vrbo: "export.preset.insurance"
            case .deposit: "export.preset.deposit"
            }
        }
        var hintKey: String {
            switch self {
            case .airbnb: "export.hint.host"
            case .booking: "export.hint.platform"
            case .vrbo: "export.hint.insurance"
            case .deposit: "export.hint.deposit"
            }
        }
    }

    /// What one export produces.
    enum Contents {
        /// PDF report, every untouched original and manifest.json, zipped as one claim packet.
        case fullPacket
        /// The PDF report on its own.
        case pdfOnly
    }

    var preset: Preset = .airbnb
    var contents: Contents = .fullPacket
    var phases: Set<Phase> = Set(Phase.allCases)
    var perPhotoLog = true
    var videosAsLinks = true
    var burnInStamp = true
    var inspectorName: String = ""
}

/// Builds the claim packet: a PDF report (cover, before and after pages, verification summary),
/// a machine-readable manifest.json, and the untouched original files, copied bit for bit.
@MainActor
enum ReportBuilder {
    struct Output {
        let folder: URL
        let pdf: URL
        /// nil for a PDF-only export.
        let manifest: URL?
        /// nil for a PDF-only export, or when the archive could not be made.
        let zip: URL?

        /// The one file to hand over: the zipped packet when there is one, otherwise the PDF.
        var primary: URL { zip ?? pdf }
    }

    /// Folder names inside the packet. Fixed English, like the manifest keys, so packets look the same everywhere.
    static func phaseFolder(_ phase: Phase) -> String {
        switch phase {
        case .checkIn: "Check-In (Before)"
        case .checkOut: "Check-Out (After)"
        case .incident: "Incident"
        }
    }

    static func safeComponent(_ raw: String, fallback: String) -> String {
        let cleaned = raw.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "-" }.joined()
        let collapsed = cleaned.split(separator: "-", omittingEmptySubsequences: true).joined(separator: "-")
        return collapsed.isEmpty ? fallback : collapsed
    }

    /// Where each original goes inside the packet:
    /// Property / YYYY-MM-DD_Guest / Check-In (Before) / 001_Kitchen.heic
    static func packetPaths(stay: Stay, captures: [Capture]) -> [UUID: String] {
        let property = safeComponent(stay.name, fallback: "Property")
        var paths: [UUID: String] = [:]
        for (index, capture) in captures.enumerated() {
            let room = safeComponent(capture.room?.displayName ?? "", fallback: "Area")
            let ext = (capture.bestOriginalFileName as NSString).pathExtension.lowercased()
            let number = String(format: "%03d", locale: Locale(identifier: "en_US_POSIX"), index + 1)
            let file = "\(number)_\(room)" + (ext.isEmpty ? "" : ".\(ext)")
            paths[capture.id] = [property, stay.exportFolderName, phaseFolder(capture.phase), file].joined(separator: "/")
        }
        return paths
    }

    /// The copy with the time printed on it, when the file exists. Never the original.
    nonisolated static func stampedCopy(of capture: Capture) -> URL? {
        let url: URL?
        switch capture.kind {
        case .photo: url = capture.originalFileName != nil && !capture.stampFailed ? capture.fileURL : nil
        case .video: url = capture.stampedURL
        }
        return url.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }

    /// "…/001_Kitchen.heic" becomes "…/001_Kitchen_time-stamped.jpg".
    nonisolated static func stampedCopyPath(for capture: Capture, original: String) -> String? {
        let name = capture.kind == .video ? capture.stampedFileName : capture.fileName
        guard let ext = name.map({ ($0 as NSString).pathExtension.lowercased() }), !ext.isEmpty else { return nil }
        return (original as NSString).deletingPathExtension + "_time-stamped." + ext
    }

    static func sortedCaptures(of stay: Stay, phases: Set<Phase>) -> [Capture] {
        stay.captures
            .filter { phases.contains($0.phase) }
            .sorted { ($0.phase.order, $0.room?.order ?? 0, $0.capturedAt) < ($1.phase.order, $1.room?.order ?? 0, $1.capturedAt) }
    }

    static func build(stay: Stay, options: ExportOptions) throws -> Output {
        let fm = FileManager.default
        let stamp = Formatters.stamp(Date(), timeZoneID: "UTC").replacingOccurrences(of: ":", with: "-")
        let baseName = "BeforeCam-\(safeComponent(stay.name, fallback: "Stay"))-\(stamp.prefix(10))"
        let folder = ReportLibrary.directory.appendingPathComponent(baseName + "-" + UUID().uuidString.prefix(4), isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)

        let captures = sortedCaptures(of: stay, phases: options.phases)
        let paths = packetPaths(stay: stay, captures: captures)
        let pdf = folder.appendingPathComponent(baseName + ".pdf")

        guard options.contents == .fullPacket else {
            try renderPDF(stay: stay, captures: captures, options: options, paths: paths).write(to: pdf, options: .atomic)
            return Output(folder: folder, pdf: pdf, manifest: nil, zip: nil)
        }

        // The untouched originals, copied byte for byte. Nothing is re-encoded, resized or renamed inside the file.
        var exported: Set<UUID> = []
        for capture in captures where capture.kind == .photo || options.videosAsLinks {
            guard let relative = paths[capture.id] else { continue }
            let source = EvidenceStore.shared.url(for: capture.bestOriginalFileName)
            guard fm.fileExists(atPath: source.path) else { continue }
            let destination = folder.appendingPathComponent(relative)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            // A packet that quietly misses a file is worse than an error message, so a failed copy stops the export.
            try fm.copyItem(at: source, to: destination)
            exported.insert(capture.id)

            // The time-stamped copy goes next to its original: the original proves, the copy explains itself.
            if let copy = stampedCopy(of: capture), let name = stampedCopyPath(for: capture, original: relative) {
                try fm.copyItem(at: copy, to: folder.appendingPathComponent(name))
            }
        }

        let manifest = folder.appendingPathComponent("manifest.json")
        try Manifest.make(stay: stay, captures: captures, paths: paths, exported: exported).write(to: manifest, options: .atomic)
        try renderPDF(stay: stay, captures: captures, options: options, paths: paths).write(to: pdf, options: .atomic)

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

    // MARK: - Report wording shared by the PDF and the screens

    /// "Captured live in camera" or "Imported file". An import is never called live.
    static func sourceLabel(_ capture: Capture) -> String {
        capture.capturedLive ? L("report.source.live") : L("report.source.imported")
    }

    /// "Network-verified time", "Device time (offline)" or a clock warning.
    static func timeLabel(_ capture: Capture) -> String {
        if capture.clockRollbackDetected { return L("report.time.rollback") }
        return capture.timeIsNetworkVerified ? L("report.time.network") : L("report.time.device")
    }

    /// The hash of the untouched original (for older captures, of the stored file).
    nonisolated static func originalHash(_ capture: Capture) -> String { capture.originalHash ?? capture.fileHash }

    static func shortHash(_ capture: Capture) -> String { String(originalHash(capture).prefix(12)) }

    static func accuracyLabel(_ capture: Capture) -> String {
        guard capture.hasLocation, let accuracy = capture.horizontalAccuracy, accuracy >= 0 else { return L("report.gps.none") }
        let measurement = Measurement(value: accuracy.rounded(), unit: UnitLength.meters)
        let formatter = MeasurementFormatter()
        formatter.locale = activeAppLocale
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = 0
        return "GPS ±" + formatter.string(from: measurement)
    }

    /// One walkthrough: the shots taken in one visit to the camera, in order.
    struct Walkthrough {
        let id: String
        let shots: [Capture]
        var start: Date { shots.first?.capturedAt ?? .distantPast }
        var elapsed: TimeInterval { (shots.last?.capturedAt ?? start).timeIntervalSince(start) }
    }

    nonisolated static func walkthroughs(in captures: [Capture]) -> [Walkthrough] {
        let grouped = Dictionary(grouping: captures.filter { $0.sessionID != nil }, by: { $0.sessionID ?? "" })
        return grouped.map { id, shots in
            Walkthrough(id: id, shots: shots.sorted { ($0.sessionShot ?? 0, $0.capturedAt) < ($1.sessionShot ?? 0, $1.capturedAt) })
        }
        .sorted { $0.start < $1.start }
    }

    nonisolated static func clock(_ date: Date, timeZoneID: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    static func elapsedLabel(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded()))
        return String(format: "%d:%02d", locale: Locale(identifier: "en_US_POSIX"), total / 60, total % 60)
    }

    // MARK: - PDF

    private static let usesLetter: Bool = {
        let region = Locale.current.region?.identifier ?? "US"
        return ["US", "CA", "MX", "PH", "CL", "CO", "VE"].contains(region)
    }()

    /// Fixed print colours. System colours such as `.label` follow dark mode and would turn white on the page.
    private enum Ink {
        static let royal = UIColor(hex: 0x1B2C85)
        static let text = UIColor(hex: 0x101A4D)
        static let muted = UIColor(hex: 0x5B6072)
        static let oat = UIColor(hex: 0xE9DFC9)
        static let cream = UIColor(hex: 0xF8F2E4)
        static let oatLine = UIColor(hex: 0xCDB98F)
        static let rust = UIColor(hex: 0xB5562B)
        static let sealed = UIColor(hex: 0x12A15A)
        static let danger = UIColor(hex: 0xE5322D)
        static let panel = UIColor(hex: 0xF3F1EC)
    }

    static func renderPDF(stay: Stay, captures: [Capture], options: ExportOptions, paths: [UUID: String] = [:]) -> Data {
        let page = usesLetter ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let inspector = options.inspectorName.trimmingCharacters(in: .whitespacesAndNewlines)
        let format = UIGraphicsPDFRendererFormat()
        // Title, Author, Creator, Subject and Keywords are set here; Core Graphics adds CreationDate and ModDate itself.
        format.documentInfo = [
            kCGPDFContextTitle as String: "\(L("export.report.title")): \(stay.name)",
            kCGPDFContextAuthor as String: inspector.isEmpty ? DeviceInfo.appVersion : "\(inspector) (\(DeviceInfo.appVersion))",
            kCGPDFContextCreator as String: DeviceInfo.appVersion,
            kCGPDFContextSubject as String: "\(L(options.preset.titleKey)) · \(Formatters.dateRange(stay.checkIn, stay.checkOut))",
            kCGPDFContextKeywords as String: "BeforeCam, SHA-256, \(stay.exportFolderName)",
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: format)
        let chainCheck = Sealer.verifyChain(of: stay)
        let now = Date()
        let nowUTC = Sealer.iso8601.string(from: now)
        let tipSeal = stay.chain.last?.seal ?? Sealer.genesis

        // Read each photo's embedded proof once, for the signature count and the log pages.
        var inspections: [UUID: ForensicImagePackager.InspectionResult] = [:]
        for c in captures where c.kind == .photo {
            inspections[c.id] = ForensicImagePackager.inspect(fileURL: c.fileURL)
        }
        let hwSignedCount = captures.filter { inspections[$0.id]?.signatureValid == true }.count

        func exportName(_ capture: Capture) -> String {
            paths[capture.id].map { ($0 as NSString).lastPathComponent } ?? capture.bestOriginalFileName
        }

        return renderer.pdfData { context in
            var y: CGFloat = margin
            let width = page.width - margin * 2
            var pageNumber = 0

            func footer() {
                let left = "BeforeCam · \(stay.name)" + (inspector.isEmpty ? "" : " · \(inspector)")
                let right = String(format: L("report.page"), locale: activeAppLocale, pageNumber)
                draw(left, font: .systemFont(ofSize: 8), color: Ink.muted,
                     in: CGRect(x: margin, y: page.height - 28, width: width * 0.72, height: 12))
                drawRight(right, font: .monospacedSystemFont(ofSize: 7.5, weight: .regular), color: Ink.muted,
                          in: CGRect(x: margin + width * 0.72, y: page.height - 28, width: width * 0.28, height: 12))
            }

            func newPage() {
                pageNumber += 1
                context.beginPage()
                y = margin
                footer()
            }

            func ensure(_ height: CGFloat) {
                if y + height > page.height - 48 { newPage() }
            }

            @discardableResult
            func text(_ string: String, font: UIFont, color: UIColor = Ink.text, spacing: CGFloat = 6) -> CGFloat {
                let height = measure(string, font: font, width: width)
                ensure(height)
                draw(string, font: font, color: color, in: CGRect(x: margin, y: y, width: width, height: height))
                y += height + spacing
                return height
            }

            func sectionTitle(_ string: String) {
                ensure(44)
                y += 6
                text(string, font: .systemFont(ofSize: 15, weight: .bold), color: Ink.royal, spacing: 4)
                Ink.oatLine.setFill()
                UIBezierPath(rect: CGRect(x: margin, y: y, width: width, height: 1)).fill()
                y += 9
            }

            // MARK: Page 1: cover block
            newPage()

            let bannerHeight: CGFloat = 96
            Ink.royal.setFill()
            UIBezierPath(roundedRect: CGRect(x: margin, y: y, width: width, height: bannerHeight), cornerRadius: 12).fill()
            draw(
                "BEFORECAM  ·  \(L("export.report.title").uppercased(with: activeAppLocale))  ·  \(L(options.preset.titleKey).uppercased(with: activeAppLocale))",
                font: .monospacedSystemFont(ofSize: 8.5, weight: .bold),
                color: Ink.oat,
                in: CGRect(x: margin + 16, y: y + 14, width: width - 32, height: 14)
            )
            draw(
                stay.name,
                font: .systemFont(ofSize: 22, weight: .bold),
                color: Ink.cream,
                in: CGRect(x: margin + 16, y: y + 32, width: width - 32, height: 28)
            )
            draw(
                "\(L(stay.type.labelKey)) · \(L(stay.role.labelKey)) · \(stay.scope.title)",
                font: .systemFont(ofSize: 10.5, weight: .medium),
                color: Ink.cream.withAlphaComponent(0.92),
                in: CGRect(x: margin + 16, y: y + 66, width: width - 32, height: 16)
            )
            y += bannerHeight + 12

            // Cover facts: label on the left, value in monospace on the right, one row each.
            func phaseSummary(_ phase: Phase) -> String {
                let items = captures.filter { $0.phase == phase }.sorted { $0.capturedAt < $1.capturedAt }
                guard let first = items.first, let last = items.last else { return "–" }
                let from = Formatters.stamp(first.capturedAt, timeZoneID: first.timeZoneID)
                let count = Formatters.count(items.count)
                if items.count == 1 { return "\(from)  (\(count))" }
                return "\(from)  –  \(clock(last.capturedAt, timeZoneID: last.timeZoneID))  (\(count))"
            }
            let photoCount = captures.filter { $0.kind == .photo }.count
            let videoCount = captures.filter { $0.kind == .video }.count
            let guest = stay.guestLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            var facts: [(String, String)] = [
                (L("report.cover.property"), stay.name),
                (L("report.cover.dates"), Formatters.dateRange(stay.checkIn, stay.checkOut)),
                (L("report.cover.guest"), guest.isEmpty ? "–" : guest),
                (L(Phase.checkIn.labelKey), phaseSummary(.checkIn)),
                (L(Phase.checkOut.labelKey), phaseSummary(.checkOut)),
                (L("report.cover.photos"), Formatters.count(photoCount)
                    + (videoCount > 0 ? "  ·  \(L("capture.video")): \(Formatters.count(videoCount))" : "")),
            ]
            if !inspector.isEmpty { facts.append((L("report.cover.preparedBy"), inspector)) }
            facts.append((L("report.generated"), "\(Formatters.stamp(now, timeZoneID: TimeZone.current.identifier))  ·  UTC \(nowUTC)"))

            let labelFont = UIFont.systemFont(ofSize: 8.5, weight: .semibold)
            let valueFont = UIFont.monospacedSystemFont(ofSize: 9.5, weight: .regular)
            let labelWidth = width * 0.30
            let valueWidth = width - labelWidth - 28
            let rowHeights = facts.map { max(measure($0.0, font: labelFont, width: labelWidth - 8), measure($0.1, font: valueFont, width: valueWidth)) + 7 }
            let factsHeight = rowHeights.reduce(0, +) + 16
            Ink.cream.setFill()
            let factsPath = UIBezierPath(roundedRect: CGRect(x: margin, y: y, width: width, height: factsHeight), cornerRadius: 10)
            factsPath.fill()
            Ink.oatLine.setStroke()
            factsPath.lineWidth = 1
            factsPath.stroke()
            var rowY = y + 10
            for (index, fact) in facts.enumerated() {
                draw(fact.0.uppercased(with: activeAppLocale), font: labelFont, color: Ink.rust,
                     in: CGRect(x: margin + 14, y: rowY + 1, width: labelWidth - 8, height: rowHeights[index]))
                draw(fact.1, font: valueFont, color: Ink.text,
                     in: CGRect(x: margin + 14 + labelWidth, y: rowY, width: valueWidth, height: rowHeights[index]))
                rowY += rowHeights[index]
            }
            y += factsHeight + 12

            // MARK: Seal check box and QR code
            let sealedCount = captures.filter { !$0.imported }.count
            let importedCount = captures.filter(\.imported).count
            let networkCount = captures.filter(\.timeIsNetworkVerified).count
            let chainOK = (chainCheck == .valid)

            let certHeight: CGFloat = 116
            let certRect = CGRect(x: margin, y: y, width: width, height: certHeight)
            (chainOK ? UIColor(hex: 0xF1FBF5) : UIColor(hex: 0xFFF2F2)).setFill()
            let certPath = UIBezierPath(roundedRect: certRect, cornerRadius: 10)
            certPath.fill()
            (chainOK ? Ink.sealed : Ink.danger).setStroke()
            certPath.lineWidth = 1.2
            certPath.stroke()

            draw(
                (chainOK ? L("report.chain.ok") : L("report.chain.warning")).uppercased(with: activeAppLocale),
                font: .systemFont(ofSize: 10.5, weight: .bold),
                color: chainOK ? Ink.sealed : Ink.danger,
                in: CGRect(x: margin + 14, y: y + 12, width: width - 120, height: 15)
            )

            let certLines = [
                "\(L("report.items")): \(captures.count)  (\(L("seal.sealed")): \(sealedCount), \(L("seal.imported")): \(importedCount))",
                "\(L("report.time.network")): \(networkCount) / \(captures.count)",
                "\(L("report.signatures")): \(hwSignedCount) (ECDSA P-256)",
                "\(L("report.chain")): \(String(tipSeal.prefix(16)))…\(String(tipSeal.suffix(8)))",
                "UTC: \(nowUTC)",
            ].joined(separator: "\n")
            draw(
                certLines,
                font: .monospacedSystemFont(ofSize: 8.5, weight: .regular),
                color: Ink.text,
                in: CGRect(x: margin + 14, y: y + 32, width: width - 122, height: 76)
            )

            let qrPayload = "BEFORECAM|stay=\(stay.id.uuidString)|chain=\(tipSeal.prefix(16))|items=\(captures.count)|utc=\(nowUTC)"
            if let qr = makeQRImage(from: qrPayload) {
                let qrSize: CGFloat = 84
                qr.draw(in: CGRect(x: certRect.maxX - qrSize - 14, y: y + 16, width: qrSize, height: qrSize))
            }
            y += certHeight + 12

            text(L("report.howToVerify"), font: .systemFont(ofSize: 8.5), color: Ink.muted, spacing: 14)

            // MARK: Flagged damage, up front for the claim
            let flagged = captures.filter(\.newDamage)
            if !flagged.isEmpty {
                let itemsText = flagged.map { item -> String in
                    let roomTitle = item.placeTitle
                    let note = item.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    let timeStr = Formatters.stamp(item.capturedAt, timeZoneID: item.timeZoneID)
                    let claim = item.damageSummary
                    return "• \(roomTitle) (\(L(item.phase.labelKey))) · \(timeStr)"
                        + (claim.isEmpty ? "" : "\n  \(claim)")
                        + (note.isEmpty ? "" : "\n  \(note)")
                }.joined(separator: "\n")

                let bodyHeight = measure(itemsText, font: .systemFont(ofSize: 9.5), width: width - 28)
                let boxHeight = 32 + bodyHeight + 12
                ensure(boxHeight + 12)
                let dmgRect = CGRect(x: margin, y: y, width: width, height: boxHeight)
                UIColor(hex: 0xFFF3F3).setFill()
                let dmgPath = UIBezierPath(roundedRect: dmgRect, cornerRadius: 10)
                dmgPath.fill()
                Ink.danger.setStroke()
                dmgPath.lineWidth = 1.2
                dmgPath.stroke()

                draw(
                    "\(L("compare.newDamage").uppercased(with: activeAppLocale)): \(Formatters.count(flagged.count))",
                    font: .systemFont(ofSize: 10, weight: .bold),
                    color: Ink.danger,
                    in: CGRect(x: margin + 14, y: y + 10, width: width - 28, height: 16)
                )
                draw(
                    itemsText,
                    font: .systemFont(ofSize: 9.5),
                    color: Ink.text,
                    in: CGRect(x: margin + 14, y: y + 29, width: width - 28, height: bodyHeight + 2)
                )
                y += boxHeight + 16
            }

            // MARK: Before and after, room by room
            let orderedRooms = stay.orderedRooms
            let orphanCaptures = captures.filter { $0.room == nil }

            for room in orderedRooms {
                let roomCaptures = captures.filter { $0.room?.id == room.id }
                guard !roomCaptures.isEmpty else { continue }

                ensure(290)
                sectionTitle(room.displayName)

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
                ensure(290)
                sectionTitle(L("report.otherCaptures"))
                for cap in orphanCaptures {
                    drawSingleCapture(cap, options: options, inspection: inspections[cap.id], width: width, margin: margin, currentY: { y }, advance: { y += $0 }, ensure: ensure, text: text)
                }
            }

            // MARK: Per-photo evidence log (optional)
            if options.perPhotoLog && !captures.isEmpty {
                newPage()
                sectionTitle(L("export.perPhotoLog"))
                for capture in captures {
                    let inspected = inspections[capture.id]
                    var logLines: [String] = [
                        "#\(capture.sequence) · \(L(capture.phase.labelKey)) · \(capture.placeTitle) · \(exportName(capture))",
                        "UTC \(Sealer.iso8601.string(from: capture.capturedAt)) · \(capture.timeZoneID) · \(timeLabel(capture))",
                    ]
                    if let offset = capture.clockOffsetSeconds {
                        logLines.append(String(format: "%@: %+.1f s", locale: Locale(identifier: "en_US_POSIX"), L("report.clockOffset"), offset))
                    }
                    var attitude: [String] = []
                    if let heading = capture.heading { attitude.append("\(L("meta.heading")) \(Formatters.heading(heading))") }
                    if let pitch = capture.pitchDegrees { attitude.append(String(format: "%@ %.0f°", locale: Locale(identifier: "en_US_POSIX"), L("report.pitch"), pitch)) }
                    if let roll = capture.rollDegrees { attitude.append(String(format: "%@ %.0f°", locale: Locale(identifier: "en_US_POSIX"), L("report.roll"), roll)) }
                    if let altitude = capture.altitude { attitude.append(String(format: "%@ %.0f m", locale: Locale(identifier: "en_US_POSIX"), L("report.altitude"), altitude)) }
                    if !attitude.isEmpty { logLines.append(attitude.joined(separator: " · ")) }
                    if let place = capture.placeLabel ?? inspected?.proof?.address, !place.isEmpty { logLines.append(place) }
                    var optics: [String] = []
                    if let lens = capture.lensLabel, !lens.isEmpty { optics.append(lens) }
                    if let iso = capture.isoValue { optics.append(String(format: "ISO %.0f", locale: Locale(identifier: "en_US_POSIX"), iso)) }
                    if let exposure = capture.exposureSeconds, exposure > 0 {
                        optics.append(exposure >= 1
                            ? String(format: "%.1f s", locale: Locale(identifier: "en_US_POSIX"), exposure)
                            : String(format: "1/%.0f s", locale: Locale(identifier: "en_US_POSIX"), 1 / exposure))
                    }
                    if let w = capture.pixelWidth, let h = capture.pixelHeight { optics.append("\(w)×\(h) px") }
                    if optics.isEmpty, let line = inspected?.proof?.optics.conciseLine, !line.isEmpty { optics.append(line) }
                    if !optics.isEmpty { logLines.append(optics.joined(separator: " · ")) }
                    logLines.append("\(L("report.original")) SHA-256: \(originalHash(capture))")
                    if capture.originalHash != nil {
                        logLines.append("\(L("report.proofCopy")) SHA-256: \(capture.fileHash)")
                    }
                    if let proof = inspected?.proof {
                        let sigStatus = (inspected?.signatureValid == true) ? "OK" : "–"
                        logLines.append("ECDSA P-256 (\(proof.hardwareBackedKey ? "Secure Enclave" : "device key")): \(sigStatus)")
                    }
                    logLines.append(capture.imported ? L("seal.imported") : "\(L("seal.sealed")): \(capture.seal)")
                    logLines.append("\(L("meta.device")): \(capture.deviceModel) · \(capture.systemVersion) · \(capture.appVersion)")
                    text(logLines.joined(separator: "\n"), font: .monospacedSystemFont(ofSize: 7, weight: .regular), color: Ink.text, spacing: 9)
                }
            }

            // MARK: Final pages: walkthrough log, then verification summary and hash table
            newPage()
            let sessions = walkthroughs(in: captures)
            if !sessions.isEmpty {
                sectionTitle(L("report.walkthrough"))
                for session in sessions {
                    guard let first = session.shots.first else { continue }
                    let total = max(session.shots.count, session.shots.compactMap(\.sessionShot).max() ?? 0)
                    let header = "\(Formatters.stamp(first.capturedAt, timeZoneID: first.timeZoneID))  ·  \(L(first.phase.labelKey))  ·  \(L("report.elapsed")) \(elapsedLabel(session.elapsed))"
                    text(header, font: .systemFont(ofSize: 9, weight: .semibold), color: Ink.text, spacing: 3)
                    let lines = session.shots.enumerated().map { index, shot -> String in
                        let number = shot.sessionShot ?? (index + 1)
                        let position = String(format: "%02d/%02d", locale: Locale(identifier: "en_US_POSIX"), number, total)
                        return "\(position)  \(clock(shot.capturedAt, timeZoneID: shot.timeZoneID))  \(shot.placeTitle)"
                    }
                    // Kept in short runs so a long walkthrough can break across pages.
                    for start in stride(from: 0, to: lines.count, by: 12) {
                        let chunk = lines[start..<min(start + 12, lines.count)].joined(separator: "\n")
                        text(chunk, font: .monospacedSystemFont(ofSize: 7.5, weight: .regular), color: Ink.text, spacing: 2)
                    }
                    y += 8
                }
            }

            sectionTitle(L("report.summary.title"))
            text(L("report.summary.intro"), font: .systemFont(ofSize: 8.5), color: Ink.muted, spacing: 10)
            for capture in captures {
                let head = "#\(capture.sequence)  \(exportName(capture))  ·  \(L(capture.phase.labelKey))  ·  \(capture.placeTitle)"
                let status = "\(sourceLabel(capture))  ·  \(timeLabel(capture))  ·  \(accuracyLabel(capture))"
                let hash = "SHA-256  \(originalHash(capture))"
                let headFont = UIFont.systemFont(ofSize: 8.5, weight: .semibold)
                let statusFont = UIFont.systemFont(ofSize: 8)
                let hashFont = UIFont.monospacedSystemFont(ofSize: 7.5, weight: .regular)
                let inner = width - 20
                let headH = measure(head, font: headFont, width: inner)
                let statusH = measure(status, font: statusFont, width: inner)
                let hashH = measure(hash, font: hashFont, width: inner)
                let blockH = headH + statusH + hashH + 16
                ensure(blockH + 5)
                Ink.panel.setFill()
                UIBezierPath(roundedRect: CGRect(x: margin, y: y, width: width, height: blockH), cornerRadius: 6).fill()
                (capture.capturedLive && !capture.clockRollbackDetected ? Ink.sealed : Ink.rust).setFill()
                UIBezierPath(roundedRect: CGRect(x: margin, y: y, width: 3, height: blockH), cornerRadius: 1.5).fill()
                draw(head, font: headFont, color: Ink.text, in: CGRect(x: margin + 12, y: y + 6, width: inner, height: headH))
                draw(status, font: statusFont, color: Ink.muted, in: CGRect(x: margin + 12, y: y + 8 + headH, width: inner, height: statusH))
                draw(hash, font: hashFont, color: Ink.text, in: CGRect(x: margin + 12, y: y + 10 + headH + statusH, width: inner, height: hashH))
                y += blockH + 5
            }
            y += 6
            text("\(L("report.chain")): \(tipSeal)", font: .monospacedSystemFont(ofSize: 7.5, weight: .regular), color: Ink.text, spacing: 4)
            text("\(L("report.generated")): UTC \(nowUTC) · \(DeviceInfo.appVersion)", font: .monospacedSystemFont(ofSize: 7.5, weight: .regular), color: Ink.muted, spacing: 4)
        }
    }

    /// Caption under a photo: when, how accurate the position was, which way the camera faced, and the short hash.
    private static func captionLines(for cap: Capture) -> String {
        var lines = [Formatters.stamp(cap.capturedAt, timeZoneID: cap.timeZoneID)]
        var where_ = accuracyLabel(cap)
        if let heading = cap.heading { where_ += " · \(Formatters.heading(heading))" }
        lines.append(where_)
        lines.append("SHA-256 \(shortHash(cap))…")
        if let seconds = cap.durationSeconds { lines.append("\(L("evidence.duration")): \(elapsedLabel(seconds))") }
        if cap.newDamage { lines.append(L("compare.newDamage")) }
        if !cap.damageSummary.isEmpty { lines.append(cap.damageSummary) }
        let note = cap.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { lines.append(note) }
        return lines.joined(separator: "\n")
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
        let captionFont = UIFont.monospacedSystemFont(ofSize: 7.5, weight: .regular)
        let captions = [captionLines(for: before), captionLines(for: after)]
        let captionH = min(96, captions.map { measure($0, font: captionFont, width: colW) }.max() ?? 40)
        let rowH = imgH + 18 + captionH + 12
        ensure(rowH)
        // Read the cursor only after `ensure`, which may have started a new page.
        let y = currentY()

        let pairs: [(Capture, CGRect, String)] = [
            (before, CGRect(x: margin, y: y, width: colW, height: imgH), captions[0]),
            (after, CGRect(x: margin + colW + gap, y: y, width: colW, height: imgH), captions[1])
        ]

        for (cap, rect, caption) in pairs {
            Ink.panel.setFill()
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
                // Photos taken since build 2 carry the watermark in the file itself; older ones get it drawn here.
                let alreadyStamped = (cap.originalFileName != nil && !cap.stampFailed) || cap.stampedFileName != nil
                    || ((cap.kind == .photo) && ForensicImagePackager.inspect(fileURL: cap.fileURL).hasVisualStamp)
                if options.burnInStamp && !alreadyStamped { drawStamp(for: cap, in: drawRect) }
            }
            let badgeColor = cap.phase == .checkIn ? Ink.sealed : (cap.newDamage ? Ink.danger : Ink.royal)
            let labelY = rect.maxY + 5
            draw(
                "\(L(cap.phase.labelKey).uppercased(with: activeAppLocale)) · #\(cap.sequence)",
                font: .systemFont(ofSize: 8.5, weight: .bold),
                color: badgeColor,
                in: CGRect(x: rect.minX, y: labelY, width: colW, height: 12)
            )
            draw(
                caption,
                font: captionFont,
                color: cap.newDamage ? Ink.danger : Ink.muted,
                in: CGRect(x: rect.minX, y: labelY + 14, width: colW, height: captionH)
            )
        }

        advance(rowH)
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
        ensure(imageHeight + 78)
        if let image {
            let imageWidth = min(width, imageHeight * image.size.width / max(image.size.height, 1))
            let rect = CGRect(x: margin, y: currentY(), width: imageWidth, height: imageHeight)
            image.draw(in: rect)
            let alreadyStamped = (capture.originalFileName != nil && !capture.stampFailed) || capture.stampedFileName != nil
                || ((capture.kind == .photo) && (inspection?.hasVisualStamp ?? false))
            if options.burnInStamp && !alreadyStamped { drawStamp(for: capture, in: rect) }
            if capture.kind == .video {
                let badge = UIImage(systemName: "play.circle.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
                badge?.draw(in: CGRect(x: rect.midX - 24, y: rect.midY - 24, width: 48, height: 48))
            }
            advance(imageHeight + 6)
        }

        var lines: [String] = []
        let status = capture.imported ? L("seal.imported") : (Sealer.verify(capture) == .valid ? L("seal.sealed") : L("seal.broken"))
        lines.append("\(L(capture.phase.labelKey)) · #\(capture.sequence) · \(Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID)) · \(status)")
        if let place = capture.placeLabel ?? inspection?.proof?.address, !place.isEmpty {
            lines.append(place)
        }
        var location = accuracyLabel(capture)
        if let lat = capture.latitude, let lon = capture.longitude { location = "\(Formatters.coordinateDMS(lat, lon)) · \(location)" }
        if let heading = capture.heading { location += " · \(L("meta.heading")): \(Formatters.heading(heading))" }
        lines.append(location)
        lines.append("SHA-256 \(shortHash(capture))… · \(sourceLabel(capture)) · \(timeLabel(capture))")
        if let seconds = capture.durationSeconds { lines.append("\(L("evidence.duration")): \(elapsedLabel(seconds))") }
        if capture.newDamage { lines.append(L("compare.newDamage")) }
        if !capture.damageSummary.isEmpty { lines.append(capture.damageSummary) }
        if !capture.note.isEmpty { lines.append(capture.note) }
        _ = text(lines.joined(separator: "\n"), .monospacedSystemFont(ofSize: 7.5, weight: .regular), capture.newDamage ? Ink.danger : Ink.muted, 14)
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

/// Machine-readable list of every file and seal. Keys and folder names are always English.
enum Manifest {
    static func make(stay: Stay, captures: [Capture], paths: [UUID: String] = [:], exported: Set<UUID>? = nil) throws -> Data {
        let items: [[String: Any]] = captures.map { capture in
            let path = paths[capture.id] ?? "originals/\(capture.bestOriginalFileName)"
            var item: [String: Any] = [
                "file": path,
                "file_name": (path as NSString).lastPathComponent,
                "included": exported?.contains(capture.id) ?? true,
                "kind": capture.kindRaw,
                "phase": capture.phaseRaw,
                "category": capture.room?.category.rawValue ?? "core",
                "room": capture.room?.templateKey ?? capture.room?.customName ?? "",
                "room_label": capture.room?.displayName ?? "",
                // Hash of the untouched original, exactly as the sensor (or the import) delivered it.
                "sha256": ReportBuilder.originalHash(capture),
                "bytes": capture.originalByteCount ?? capture.byteCount,
                "capture_source": capture.capturedLive ? "live_camera" : "imported",
                "captured_at_utc": Sealer.iso8601.string(from: capture.capturedAt),
                "captured_at": Sealer.iso8601.string(from: capture.capturedAt),
                "captured_at_local": Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID),
                "time_zone": capture.timeZoneID,
                "time_verification": capture.clockRollbackDetected
                    ? "clock_change_detected"
                    : (capture.timeIsNetworkVerified ? "network_verified" : "device_time_offline"),
                "clock_rollback_detected": capture.clockRollbackDetected,
                "system_uptime_s": capture.systemUptime,
                "imported": capture.imported,
                "new_damage": capture.newDamage,
                "note": capture.note,
                "device": capture.deviceModel,
                "os": capture.systemVersion,
                "app": capture.appVersion,
                "seal_version": capture.sealVersion,
            ]
            if capture.originalHash != nil {
                // The watermarked JPEG copy shown in the PDF. The seal chain runs over this hash,
                // and the original's hash is part of the sealed text (seal_input).
                item["proof_copy_sha256"] = capture.fileHash
                item["proof_copy_bytes"] = capture.byteCount
            }
            if !capture.imported {
                item["sequence"] = capture.sequence
                item["previous_seal"] = capture.previousSeal
                item["seal"] = capture.seal
                item["sealed_sha256"] = capture.fileHash
                item["seal_input"] = Sealer.metadata(for: capture, stayID: stay.id).canonical
            }
            if let offset = capture.clockOffsetSeconds { item["clock_offset_s"] = offset }
            if let lat = capture.latitude { item["latitude"] = lat }
            if let lon = capture.longitude { item["longitude"] = lon }
            if let accuracy = capture.horizontalAccuracy { item["accuracy_m"] = accuracy }
            if let altitude = capture.altitude { item["altitude_m"] = altitude }
            if let heading = capture.heading { item["heading_deg"] = heading }
            if let pitch = capture.pitchDegrees { item["pitch_deg"] = pitch }
            if let roll = capture.rollDegrees { item["roll_deg"] = roll }
            if let place = capture.placeLabel, !place.isEmpty { item["place"] = place }
            if let lens = capture.lensLabel, !lens.isEmpty { item["lens"] = lens }
            if let iso = capture.isoValue { item["iso"] = iso }
            if let exposure = capture.exposureSeconds { item["exposure_s"] = exposure }
            if let width = capture.pixelWidth { item["pixel_width"] = width }
            if let height = capture.pixelHeight { item["pixel_height"] = height }
            if let seconds = capture.durationSeconds { item["duration_s"] = seconds }
            if let recovered = capture.recoveredAt { item["recovered_at_utc"] = Sealer.iso8601.string(from: recovered) }
            if capture.stampFailed { item["stamp_missing"] = true }
            if let hash = capture.stampedHash { item["stamped_copy_sha256"] = hash }
            if exported?.contains(capture.id) == true, ReportBuilder.stampedCopy(of: capture) != nil,
               let copy = ReportBuilder.stampedCopyPath(for: capture, original: path) {
                item["stamped_copy_file"] = copy
            }
            if !capture.damageItem.isEmpty { item["damaged_item"] = capture.damageItem }
            if !capture.damagePurchased.isEmpty { item["damaged_item_purchased"] = capture.damagePurchased }
            if !capture.damageCost.isEmpty { item["damaged_item_cost"] = capture.damageCost }
            if let session = capture.sessionID { item["session_id"] = session }
            if let shot = capture.sessionShot { item["session_shot"] = shot }
            if capture.kind == .photo {
                let inspected = ForensicImagePackager.inspect(fileURL: capture.fileURL)
                if let proof = inspected.proof {
                    item["raw_sensor_sha256"] = proof.rawSensorSHA256
                    item["hardware_backed_key"] = proof.hardwareBackedKey
                    item["hardware_signature_verified"] = inspected.signatureValid
                    item["hardware_signature_der_b64"] = proof.signatureDER
                    item["hardware_pubkey_x963_b64"] = proof.publicKeyX963
                    if item["place"] == nil, let addr = proof.address { item["place"] = addr }
                    if !proof.optics.conciseLine.isEmpty { item["optics"] = proof.optics.conciseLine }
                }
            }
            return item
        }

        // The walkthrough log: every visit to the camera, shot by shot, with the time between them.
        let sessions: [[String: Any]] = ReportBuilder.walkthroughs(in: captures).map { session in
            var previous: Date?
            let shots: [[String: Any]] = session.shots.enumerated().map { index, shot in
                var entry: [String: Any] = [
                    "shot": shot.sessionShot ?? (index + 1),
                    "file": paths[shot.id] ?? "originals/\(shot.bestOriginalFileName)",
                    "at_utc": Sealer.iso8601.string(from: shot.capturedAt),
                    "at_local": ReportBuilder.clock(shot.capturedAt, timeZoneID: shot.timeZoneID),
                    "room": shot.room?.displayName ?? "",
                ]
                if let previous { entry["seconds_since_previous"] = shot.capturedAt.timeIntervalSince(previous).rounded() }
                previous = shot.capturedAt
                return entry
            }
            return [
                "session_id": session.id,
                "phase": session.shots.first?.phaseRaw ?? "",
                "started_at_utc": Sealer.iso8601.string(from: session.start),
                "shot_count": session.shots.count,
                "elapsed_s": session.elapsed.rounded(),
                "shots": shots,
            ]
        }

        let root: [String: Any] = [
            "format": "beforecam-manifest/2",
            "seal_algorithm": "seal = SHA-256(previous_seal + '\\n' + seal_input + '\\n' + sealed_sha256)",
            "verify": "Compute the SHA-256 of each file and compare it with sha256. For photos taken with seal_version 2, sha256 also appears inside seal_input as the 'original' line.",
            "genesis": Sealer.genesis,
            "stay": [
                "id": stay.id.uuidString,
                "name": stay.name,
                "guest_label": stay.guestLabel,
                "folder": stay.exportFolderName,
                "type": stay.typeRaw,
                "role": stay.roleRaw,
                "scope": stay.scopeRaw,
                "check_in": Sealer.iso8601.string(from: stay.checkIn),
                "check_out": Sealer.iso8601.string(from: stay.checkOut),
            ],
            "summary": [
                "items": captures.count,
                "live_camera": captures.filter(\.capturedLive).count,
                "imported": captures.filter(\.imported).count,
                "network_verified_time": captures.filter(\.timeIsNetworkVerified).count,
                "clock_change_detected": captures.filter(\.clockRollbackDetected).count,
            ],
            "generated_at": Sealer.iso8601.string(from: Date()),
            "generator": DeviceInfo.appVersion,
            "items": items,
            "walkthroughs": sessions,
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
