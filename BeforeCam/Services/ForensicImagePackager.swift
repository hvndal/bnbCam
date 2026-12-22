import CoreLocation
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Packages every freshly captured photo with:
/// 1. Real optical camera sensor metadata extracted directly from AVCapturePhoto (lens, f-stop, shutter, ISO, resolution).
/// 2. A high-resolution burned-in forensic evidence card right on the image pixels (when burnInStamp is enabled).
/// 3. Full self-verifying EXIF/IPTC/TIFF/GPS metadata embedded inside the saved HEIC/JPEG file itself,
///    signed with the iPhone's Secure Enclave P-256 hardware key to resist AI spoofing and tampering.
enum ForensicImagePackager {
    struct OpticsInfo: Codable, Equatable {
        var make: String?
        var model: String?
        var lensModel: String?
        var focalLengthMM: Double?
        var focalLength35mm: Int?
        var fNumber: Double?
        var exposureTime: Double?
        var iso: Int?
        var pixelWidth: Int?
        var pixelHeight: Int?

        var conciseLine: String {
            var parts: [String] = []
            if let eq35 = focalLength35mm, eq35 > 0 {
                parts.append("\(eq35)mm")
            } else if let fl = focalLengthMM, fl > 0 {
                parts.append(String(format: "%.1fmm", locale: Locale(identifier: "en_US_POSIX"), fl))
            }
            if let f = fNumber, f > 0 {
                parts.append(String(format: "f/%.1f", locale: Locale(identifier: "en_US_POSIX"), f))
            }
            if let exp = exposureTime, exp > 0 {
                if exp < 0.5 {
                    parts.append("1/\(Int((1.0 / exp).rounded()))s")
                } else {
                    parts.append(String(format: "%.1fs", locale: Locale(identifier: "en_US_POSIX"), exp))
                }
            }
            if let iso, iso > 0 {
                parts.append("ISO \(iso)")
            }
            if let w = pixelWidth, let h = pixelHeight, w > 0, h > 0 {
                parts.append("\(w)×\(h)")
            }
            return parts.joined(separator: " · ")
        }
    }

    struct EmbeddedProof: Codable, Equatable {
        let format: String
        let stayID: String
        let stayName: String
        let captureID: String
        let sequence: Int
        let phase: String
        let room: String
        let capturedAtUTC: String
        let timeZoneID: String
        let systemUptimeSeconds: Double
        let address: String?
        let latitude: Double?
        let longitude: Double?
        let altitudeMeters: Double?
        let horizontalAccuracyMeters: Double?
        let headingDegrees: Double?
        let deviceModelID: String
        let deviceMarketingName: String
        let systemVersion: String
        let appVersion: String
        let rawSensorSHA256: String
        let previousSeal: String
        let visualStampBurnedIn: Bool
        let optics: OpticsInfo
        let hardwareBackedKey: Bool
        let publicKeyX963: String
        let signatureDER: String

        /// Exact deterministic signing input covering every anti-spoof field (excluding signature itself).
        var canonicalSigningPayload: Data {
            func num(_ v: Double?, _ digits: Int) -> String {
                guard let v else { return "-" }
                return String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), v)
            }
            let lines = [
                format,
                "stay=\(stayID)",
                "capture=\(captureID)",
                "seq=\(sequence)",
                "phase=\(phase)",
                "room=\(room)",
                "utc=\(capturedAtUTC)",
                "tz=\(timeZoneID)",
                "uptime=\(num(systemUptimeSeconds, 3))",
                "addr=\(address ?? "-")",
                "lat=\(num(latitude, 6))",
                "lon=\(num(longitude, 6))",
                "alt=\(num(altitudeMeters, 1))",
                "acc=\(num(horizontalAccuracyMeters, 1))",
                "hdg=\(num(headingDegrees, 1))",
                "dev=\(deviceModelID)",
                "os=\(systemVersion)",
                "app=\(appVersion)",
                "raw_sha256=\(rawSensorSHA256)",
                "prev_seal=\(previousSeal)",
                "stamped=\(visualStampBurnedIn ? "1" : "0")",
                "optics=\(optics.conciseLine)",
                "lens=\(optics.lensModel ?? "-")",
                "hw=\(hardwareBackedKey ? "SE" : "KC")",
                "pub=\(publicKeyX963)"
            ]
            return Data(lines.joined(separator: "\n").utf8)
        }
    }

    struct CaptureInput {
        let rawPhotoData: Data
        let stayID: UUID
        let stayName: String
        let captureID: UUID
        let sequence: Int
        let phaseRaw: String
        let phaseDisplay: String
        let roomDisplay: String
        let capturedAt: Date
        let systemUptime: Double
        let timeZoneID: String
        let location: CLLocation?
        let address: String?
        let headingDegrees: Double?
        let deviceModelID: String
        let deviceMarketingName: String
        let systemVersion: String
        let appVersion: String
        let previousSeal: String
        let burnInStamp: Bool
        var burnInLocation: Bool = true
        /// True for the watermarked proof copy: always a JPEG, kept apart from the untouched original.
        var proofCopyAsJPEG: Bool = false
    }

    struct PackagedResult {
        let data: Data
        let fileExtension: String
        let proof: EmbeddedProof
        /// True only when the stamp really is on the pixels of `data`.
        let stamped: Bool
    }

    // MARK: - Package Captured Photo

    /// Takes raw sensor HEIC/JPEG bytes, extracts genuine optical EXIF metadata, signs the forensic
    /// record with the Secure Enclave key, optionally burns the visual proof card into the image pixels,
    /// and re-encodes with ALL original camera EXIF/TIFF/GPS + embedded cryptographic proof metadata intact.
    static func packagePhoto(_ input: CaptureInput) -> PackagedResult {
        let rawHash = Sealer.sha256(input.rawPhotoData)
        let sourceProps = extractProperties(from: input.rawPhotoData)
        let optics = extractOptics(from: sourceProps, imageData: input.rawPhotoData)

        let lat = (input.location?.horizontalAccuracy ?? -1) >= 0 ? input.location?.coordinate.latitude : nil
        let lon = (input.location?.horizontalAccuracy ?? -1) >= 0 ? input.location?.coordinate.longitude : nil
        let alt = (input.location?.verticalAccuracy ?? -1) >= 0 ? input.location?.altitude : nil
        let acc = (input.location?.horizontalAccuracy ?? -1) >= 0 ? input.location?.horizontalAccuracy : nil
        let utcString = Sealer.iso8601.string(from: input.capturedAt)

        // Atomically resolve the hardware key ONCE and sign the canonical payload embedding that exact public key
        func makeProof(stamped: Bool, pubKey: String, hwBacked: Bool, signature: String) -> EmbeddedProof {
            EmbeddedProof(
                format: "beforecam-proof/2",
                stayID: input.stayID.uuidString,
                stayName: input.stayName,
                captureID: input.captureID.uuidString,
                sequence: input.sequence,
                phase: input.phaseRaw,
                room: input.roomDisplay,
                capturedAtUTC: utcString,
                timeZoneID: input.timeZoneID,
                systemUptimeSeconds: input.systemUptime,
                address: input.address,
                latitude: lat,
                longitude: lon,
                altitudeMeters: alt,
                horizontalAccuracyMeters: acc,
                headingDegrees: input.headingDegrees,
                deviceModelID: input.deviceModelID,
                deviceMarketingName: input.deviceMarketingName,
                systemVersion: input.systemVersion,
                appVersion: input.appVersion,
                rawSensorSHA256: rawHash,
                previousSeal: input.previousSeal,
                visualStampBurnedIn: stamped,
                optics: optics,
                hardwareBackedKey: hwBacked,
                publicKeyX963: pubKey,
                signatureDER: signature
            )
        }

        func signProof(stamped: Bool) -> EmbeddedProof {
            let signature = SecureEnclaveSigner.signCanonical { pubKey, hwBacked in
                makeProof(stamped: stamped, pubKey: pubKey, hwBacked: hwBacked, signature: "").canonicalSigningPayload
            }
            return makeProof(
                stamped: stamped,
                pubKey: signature?.publicKeyX963Base64 ?? "",
                hwBacked: signature?.hardwareBacked ?? false,
                signature: signature?.signatureDERBase64 ?? ""
            )
        }
        /// When the picture cannot be drawn or encoded, the copy is the camera's file as is, and its proof says so.
        func unstampedResult() -> PackagedResult {
            PackagedResult(data: input.rawPhotoData,
                           fileExtension: CaptureRecorder.imageExtension(for: input.rawPhotoData),
                           proof: signProof(stamped: false),
                           stamped: false)
        }
        let signedProof = signProof(stamped: input.burnInStamp)

        // Render upright image with burned-in forensic evidence banner (if burnInStamp is ON)
        guard let baseImage = UIImage(data: input.rawPhotoData) else {
            return unstampedResult()
        }

        let outputImage: UIImage
        if input.burnInStamp {
            outputImage = renderStampedImage(baseImage, input: input, proof: signedProof)
        } else {
            outputImage = normalizeOrientation(baseImage)
        }

        let metadata = buildEnrichedMetadata(base: sourceProps, input: input, proof: signedProof, finalPixelSize: outputImage.size)
        if let encoded = encodeImage(outputImage, metadata: metadata, preferJPEG: input.proofCopyAsJPEG) {
            return PackagedResult(data: encoded.data, fileExtension: encoded.ext, proof: signedProof, stamped: input.burnInStamp)
        }

        return unstampedResult()
    }

    // MARK: - Read & Verify Embedded Metadata Straight From Any Saved Photo

    struct InspectionResult {
        let proof: EmbeddedProof?
        let optics: OpticsInfo
        let signatureValid: Bool
        let hasVisualStamp: Bool
    }

    static func inspect(fileURL: URL) -> InspectionResult {
        guard let data = try? Data(contentsOf: fileURL) else {
            return InspectionResult(proof: nil, optics: OpticsInfo(), signatureValid: false, hasVisualStamp: false)
        }
        return inspect(data: data)
    }

    static func inspect(data: Data) -> InspectionResult {
        let props = extractProperties(from: data)
        let optics = extractOptics(from: props, imageData: data)

        var candidates: [String] = []
        if let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            if let s = exif[kCGImagePropertyExifUserComment as String] as? String {
                candidates.append(s)
            } else if let d = exif[kCGImagePropertyExifUserComment as String] as? Data,
                      let s = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .ascii) {
                candidates.append(s)
            }
        }
        if let iptc = props[kCGImagePropertyIPTCDictionary as String] as? [String: Any],
           let special = iptc[kCGImagePropertyIPTCSpecialInstructions as String] as? String {
            candidates.append(special)
        }

        for raw in candidates {
            if let jsonData = extractProofJSON(from: raw),
               let proof = try? JSONDecoder().decode(EmbeddedProof.self, from: jsonData) {
                let sigValid = !proof.signatureDER.isEmpty && SecureEnclaveSigner.verify(
                    payload: proof.canonicalSigningPayload,
                    publicKeyX963Base64: proof.publicKeyX963,
                    signatureDERBase64: proof.signatureDER
                )
                return InspectionResult(
                    proof: proof,
                    optics: proof.optics.conciseLine.isEmpty ? optics : proof.optics,
                    signatureValid: sigValid,
                    hasVisualStamp: proof.visualStampBurnedIn
                )
            }
        }
        return InspectionResult(proof: nil, optics: optics, signatureValid: false, hasVisualStamp: false)
    }

    // MARK: - Visual Forensic Stamp Rendering

    private static func normalizeOrientation(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up, image.scale == 1.0 { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func renderStampedImage(_ image: UIImage, input: CaptureInput, proof: EmbeddedProof) -> UIImage {
        let upright = normalizeOrientation(image)
        let size = upright.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            upright.draw(in: CGRect(origin: .zero, size: size))

            let shortSide = min(size.width, size.height)
            let pad = max(18, shortSide * 0.028)
            let innerPad = max(16, shortSide * 0.022)
            let titleSize = max(15, shortSide * 0.021)
            let bodySize = max(13, shortSide * 0.0175)
            let monoSize = max(11.5, shortSide * 0.0155)

            let titleFont = UIFont.systemFont(ofSize: titleSize, weight: .bold)
            let bodyFont = UIFont.monospacedSystemFont(ofSize: bodySize, weight: .semibold)
            let monoFont = UIFont.monospacedSystemFont(ofSize: monoSize, weight: .medium)

            // Build real human-readable forensic evidence lines
            // Property and room label, so the copy explains itself wherever it ends up.
            let placeLabel = [input.stayName, input.roomDisplay]
                .filter { !$0.isEmpty }
                .joined(separator: " / ")
                .uppercased()
            let headerLeft = "BEFORECAM SEALED · #\(proof.sequence) · \(input.phaseDisplay.uppercased())"
                + (placeLabel.isEmpty ? "" : " · \(placeLabel)")

            let localStamp = Formatters.hudStamp(input.capturedAt, timeZoneID: input.timeZoneID)
            let uptimeStr = String(format: "%.1fs", locale: Locale(identifier: "en_US_POSIX"), input.systemUptime)
            let timeLine = "\(localStamp)  |  UTC \(proof.capturedAtUTC)  |  UP \(uptimeStr)"

            var placeParts: [String] = []
            if input.burnInLocation {
                if let addr = proof.address, !addr.isEmpty {
                    placeParts.append(addr)
                }
                if let lat = proof.latitude, let lon = proof.longitude {
                    var coord = Formatters.coordinateDMS(lat, lon)
                    if let acc = proof.horizontalAccuracyMeters {
                        coord += String(format: " (±%.0fm)", locale: Locale(identifier: "en_US_POSIX"), acc)
                    }
                    placeParts.append(coord)
                }
                if let alt = proof.altitudeMeters {
                    placeParts.append(String(format: "ALT %.0fm", locale: Locale(identifier: "en_US_POSIX"), alt))
                }
                if let hdg = proof.headingDegrees {
                    placeParts.append("HDG \(Formatters.heading(hdg))")
                }
            } else {
                placeParts.append("LOCATION BURN-IN OFF")
            }
            let placeLine = placeParts.isEmpty ? "LOCATION NOT RECORDED" : placeParts.joined(separator: "  ·  ")

            var deviceParts = ["\(proof.deviceMarketingName) (\(proof.deviceModelID))", proof.systemVersion]
            if !proof.optics.conciseLine.isEmpty {
                deviceParts.append(proof.optics.conciseLine)
            }
            let deviceLine = deviceParts.joined(separator: "  ·  ")

            let rawShort = "\(proof.rawSensorSHA256.prefix(12))…\(proof.rawSensorSHA256.suffix(8))"
            let prevShort = proof.previousSeal == Sealer.genesis ? "GENESIS" : "\(proof.previousSeal.prefix(10))…"
            let sigTag = proof.hardwareBackedKey ? "SE-ECDSA-P256" : "ECDSA-P256"
            let sigShort = proof.signatureDER.isEmpty ? "UNSIGNED" : "\(proof.signatureDER.prefix(10))…"
            let cryptoLine = "RAW SHA-256 \(rawShort)  ·  PREV \(prevShort)  ·  \(sigTag) \(sigShort)"

            let cardWidth = size.width - pad * 2
            let textWidth = cardWidth - innerPad * 2
            let lineGap = max(6, shortSide * 0.008)

            func textHeight(_ str: String, font: UIFont) -> CGFloat {
                let rect = (str as NSString).boundingRect(
                    with: CGSize(width: textWidth, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: font],
                    context: nil
                )
                return ceil(rect.height)
            }

            let h0 = textHeight(headerLeft, font: titleFont)
            let h1 = textHeight(timeLine, font: bodyFont)
            let h2 = textHeight(placeLine, font: monoFont)
            let h3 = textHeight(deviceLine, font: monoFont)
            let h4 = textHeight(cryptoLine, font: monoFont)

            let cardHeight = innerPad * 2 + h0 + h1 + h2 + h3 + h4 + lineGap * 4
            let cardRect = CGRect(x: pad, y: size.height - pad - cardHeight, width: cardWidth, height: cardHeight)
            let cornerRadius = max(16, shortSide * 0.022)

            // Frosted dark forensic card backing
            let cg = ctx.cgContext
            cg.saveGState()
            let path = UIBezierPath(roundedRect: cardRect, cornerRadius: cornerRadius)
            UIColor(red: 0.04, green: 0.06, blue: 0.10, alpha: 0.78).setFill()
            path.fill()
            UIColor.white.withAlphaComponent(0.24).setStroke()
            path.lineWidth = max(1.5, shortSide * 0.002)
            path.stroke()

            // Emerald vertical accent bar on left edge of card
            let barRect = CGRect(x: cardRect.minX + 6, y: cardRect.minY + innerPad * 0.75, width: max(4, shortSide * 0.006), height: cardRect.height - innerPad * 1.5)
            UIColor(hex: 0x30D17C).setFill()
            UIBezierPath(roundedRect: barRect, cornerRadius: barRect.width / 2).fill()
            cg.restoreGState()

            var y = cardRect.minY + innerPad
            let x = cardRect.minX + innerPad + max(8, shortSide * 0.01)
            let drawWidth = cardRect.maxX - innerPad - x

            func drawLine(_ str: String, font: UIFont, color: UIColor, height: CGFloat) {
                (str as NSString).draw(
                    with: CGRect(x: x, y: y, width: drawWidth, height: height + 2),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: font, .foregroundColor: color],
                    context: nil
                )
                y += height + lineGap
            }

            drawLine(headerLeft, font: titleFont, color: UIColor(hex: 0x30D17C), height: h0)
            drawLine(timeLine, font: bodyFont, color: .white, height: h1)
            drawLine(placeLine, font: monoFont, color: UIColor.white.withAlphaComponent(0.92), height: h2)
            drawLine(deviceLine, font: monoFont, color: UIColor.white.withAlphaComponent(0.84), height: h3)
            drawLine(cryptoLine, font: monoFont, color: UIColor(hex: 0x8AB4FF), height: h4)
        }
    }

    // MARK: - EXIF / IPTC / TIFF / GPS Metadata Embedding

    private static func buildEnrichedMetadata(base: [String: Any], input: CaptureInput, proof: EmbeddedProof, finalPixelSize: CGSize) -> [String: Any] {
        var props = base
        // Normalized image pixels are upright (.up == EXIF orientation 1)
        props[kCGImagePropertyOrientation as String] = 1
        props[kCGImagePropertyPixelWidth as String] = Int(finalPixelSize.width)
        props[kCGImagePropertyPixelHeight as String] = Int(finalPixelSize.height)

        let proofToken: String = {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            guard let data = try? encoder.encode(proof) else { return "" }
            return "BEFORECAM_PROOF_V2_B64:" + data.base64EncodedString()
        }()

        let readableSummary = buildReadableCaption(input: input, proof: proof)

        // 1. EXIF dictionary (preserves real Apple camera optics & adds pure-ASCII Base64 UserComment proof)
        var exif = (props[kCGImagePropertyExifDictionary as String] as? [String: Any]) ?? [:]
        exif[kCGImagePropertyExifUserComment as String] = proofToken
        exif[kCGImagePropertyExifPixelXDimension as String] = Int(finalPixelSize.width)
        exif[kCGImagePropertyExifPixelYDimension as String] = Int(finalPixelSize.height)
        if exif[kCGImagePropertyExifDateTimeOriginal as String] == nil {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.timeZone = TimeZone(identifier: input.timeZoneID) ?? .current
            df.dateFormat = "yyyy:MM:dd HH:mm:ss"
            let ts = df.string(from: input.capturedAt)
            exif[kCGImagePropertyExifDateTimeOriginal as String] = ts
            exif[kCGImagePropertyExifDateTimeDigitized as String] = ts
        }
        let tzOffsetSeconds = (TimeZone(identifier: input.timeZoneID) ?? .current).secondsFromGMT(for: input.capturedAt)
        let sign = tzOffsetSeconds >= 0 ? "+" : "-"
        let absSec = abs(tzOffsetSeconds)
        let offsetStr = String(format: "%@%02d:%02d", sign, absSec / 3600, (absSec % 3600) / 60)
        exif[kCGImagePropertyExifOffsetTimeOriginal as String] = offsetStr
        props[kCGImagePropertyExifDictionary as String] = exif

        // 2. TIFF dictionary (Device Make/Model, Software, Human-Readable Description)
        var tiff = (props[kCGImagePropertyTIFFDictionary as String] as? [String: Any]) ?? [:]
        if tiff[kCGImagePropertyTIFFMake as String] == nil {
            tiff[kCGImagePropertyTIFFMake as String] = "Apple"
        }
        if tiff[kCGImagePropertyTIFFModel as String] == nil {
            tiff[kCGImagePropertyTIFFModel as String] = proof.deviceMarketingName
        }
        tiff[kCGImagePropertyTIFFSoftware as String] = "\(proof.appVersion) (Hardware Signed)"
        tiff[kCGImagePropertyTIFFImageDescription as String] = readableSummary
        tiff[kCGImagePropertyTIFFOrientation as String] = 1
        props[kCGImagePropertyTIFFDictionary as String] = tiff

        // 3. IPTC dictionary (Shows directly in Apple Photos Info panel, macOS Preview, ExifTool)
        var iptc = (props[kCGImagePropertyIPTCDictionary as String] as? [String: Any]) ?? [:]
        iptc[kCGImagePropertyIPTCCaptionAbstract as String] = readableSummary
        iptc[kCGImagePropertyIPTCHeadline as String] = "BeforeCam Sealed #\(proof.sequence) · \(input.stayName) · \(input.roomDisplay)"
        iptc[kCGImagePropertyIPTCOriginatingProgram as String] = "BeforeCam"
        iptc[kCGImagePropertyIPTCProgramVersion as String] = proof.appVersion
        iptc[kCGImagePropertyIPTCSpecialInstructions as String] = proofToken
        var keywords = ["BeforeCam", "Sealed", "SHA-256", "HardwareSigned", input.phaseDisplay]
        if !input.roomDisplay.isEmpty { keywords.append(input.roomDisplay) }
        iptc[kCGImagePropertyIPTCKeywords as String] = keywords
        if let addr = proof.address, !addr.isEmpty {
            iptc[kCGImagePropertyIPTCSubLocation as String] = addr
        }
        props[kCGImagePropertyIPTCDictionary as String] = iptc

        // 4. GPS dictionary (full coordinates + altitude + compass direction + UTC timestamp)
        var gps = (props[kCGImagePropertyGPSDictionary as String] as? [String: Any]) ?? [:]
        if let lat = proof.latitude, let lon = proof.longitude {
            gps[kCGImagePropertyGPSLatitude as String] = abs(lat)
            gps[kCGImagePropertyGPSLatitudeRef as String] = lat >= 0 ? "N" : "S"
            gps[kCGImagePropertyGPSLongitude as String] = abs(lon)
            gps[kCGImagePropertyGPSLongitudeRef as String] = lon >= 0 ? "E" : "W"
        }
        if let alt = proof.altitudeMeters {
            gps[kCGImagePropertyGPSAltitude as String] = abs(alt)
            gps[kCGImagePropertyGPSAltitudeRef as String] = alt >= 0 ? 0 : 1
        }
        if let acc = proof.horizontalAccuracyMeters {
            gps[kCGImagePropertyGPSHPositioningError as String] = acc
        }
        if let hdg = proof.headingDegrees, hdg >= 0 {
            gps[kCGImagePropertyGPSImgDirection as String] = hdg
            gps[kCGImagePropertyGPSImgDirectionRef as String] = "T"
        }
        let dateF = DateFormatter()
        dateF.locale = Locale(identifier: "en_US_POSIX")
        dateF.timeZone = TimeZone(identifier: "UTC")
        dateF.dateFormat = "yyyy:MM:dd"
        let timeF = DateFormatter()
        timeF.locale = Locale(identifier: "en_US_POSIX")
        timeF.timeZone = TimeZone(identifier: "UTC")
        timeF.dateFormat = "HH:mm:ss.SS"
        gps[kCGImagePropertyGPSDateStamp as String] = dateF.string(from: input.capturedAt)
        gps[kCGImagePropertyGPSTimeStamp as String] = timeF.string(from: input.capturedAt)
        props[kCGImagePropertyGPSDictionary as String] = gps

        return props
    }

    private static func buildReadableCaption(input: CaptureInput, proof: EmbeddedProof) -> String {
        var lines: [String] = [
            "BeforeCam Sealed Evidence #\(proof.sequence) (\(input.phaseDisplay) · \(input.stayName)\(input.roomDisplay.isEmpty ? "" : " · \(input.roomDisplay)"))",
            "Captured: \(Formatters.hudStamp(input.capturedAt, timeZoneID: input.timeZoneID)) | UTC: \(proof.capturedAtUTC) | Uptime: \(String(format: "%.3fs", locale: Locale(identifier: "en_US_POSIX"), proof.systemUptimeSeconds))"
        ]
        if let addr = proof.address, !addr.isEmpty {
            lines.append("Address: \(addr)")
        }
        if let lat = proof.latitude, let lon = proof.longitude {
            var loc = "GPS: \(Formatters.coordinateDMS(lat, lon))"
            if let acc = proof.horizontalAccuracyMeters {
                loc += String(format: " (±%.1fm)", locale: Locale(identifier: "en_US_POSIX"), acc)
            }
            if let alt = proof.altitudeMeters {
                loc += String(format: " · Alt %.1fm", locale: Locale(identifier: "en_US_POSIX"), alt)
            }
            if let hdg = proof.headingDegrees {
                loc += " · Heading \(Formatters.heading(hdg))"
            }
            lines.append(loc)
        }
        var deviceLine = "Device: \(proof.deviceMarketingName) (\(proof.deviceModelID)) · \(proof.systemVersion) · \(proof.appVersion)"
        if !proof.optics.conciseLine.isEmpty {
            deviceLine += " · Optics: \(proof.optics.conciseLine)"
        }
        lines.append(deviceLine)
        lines.append("Raw Sensor SHA-256: \(proof.rawSensorSHA256)")
        lines.append("Previous Chain Seal: \(proof.previousSeal)")
        lines.append("Hardware Signature (\(proof.hardwareBackedKey ? "Secure Enclave P-256" : "Device Key P-256")): \(proof.signatureDER.prefix(32))…")
        return lines.joined(separator: "\n")
    }

    private static func encodeImage(_ image: UIImage, metadata: [String: Any], preferJPEG: Bool = false) -> (data: Data, ext: String)? {
        guard let cgImage = image.cgImage else { return nil }
        // The proof copy is a JPEG (opens everywhere, uploads to any claim form). Otherwise prefer HEIC
        // and fall back to JPEG if HEIC is unavailable (e.g. simulator).
        let heic: (CFString, String) = (UTType.heic.identifier as CFString, "heic")
        let jpeg: (CFString, String) = (UTType.jpeg.identifier as CFString, "jpg")
        let targets: [(CFString, String)] = preferJPEG ? [jpeg] : [heic, jpeg]
        for (uti, ext) in targets {
            let buffer = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(buffer, uti, 1, nil) else { continue }
            var options = metadata
            options[kCGImageDestinationLossyCompressionQuality as String] = 0.92
            CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
            if CGImageDestinationFinalize(destination), buffer.length > 0 {
                return (buffer as Data, ext)
            }
        }
        return nil
    }

    private static func extractProperties(from data: Data) -> [String: Any] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return [:]
        }
        return props
    }

    private static func extractOptics(from props: [String: Any], imageData: Data) -> OpticsInfo {
        let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any]
        let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
        let isoArray = exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber]

        var w = props[kCGImagePropertyPixelWidth as String] as? Int
        var h = props[kCGImagePropertyPixelHeight as String] as? Int
        if (w == nil || h == nil), let ui = UIImage(data: imageData) {
            w = Int(ui.size.width * ui.scale)
            h = Int(ui.size.height * ui.scale)
        }

        return OpticsInfo(
            make: tiff?[kCGImagePropertyTIFFMake as String] as? String,
            model: tiff?[kCGImagePropertyTIFFModel as String] as? String,
            lensModel: exif?[kCGImagePropertyExifLensModel as String] as? String,
            focalLengthMM: (exif?[kCGImagePropertyExifFocalLength as String] as? NSNumber)?.doubleValue,
            focalLength35mm: (exif?[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? NSNumber)?.intValue,
            fNumber: (exif?[kCGImagePropertyExifFNumber as String] as? NSNumber)?.doubleValue,
            exposureTime: (exif?[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue,
            iso: isoArray?.first?.intValue,
            pixelWidth: w,
            pixelHeight: h
        )
    }

    private static func extractProofJSON(from comment: String) -> Data? {
        let b64Prefix = "BEFORECAM_PROOF_V2_B64:"
        if let range = comment.range(of: b64Prefix) {
            let token = comment[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if let decoded = Data(base64Encoded: token) {
                return decoded
            }
        }
        let prefix = "BEFORECAM_PROOF_V2:"
        if let range = comment.range(of: prefix) {
            return Data(comment[range.upperBound...].utf8)
        }
        if comment.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") {
            return Data(comment.utf8)
        }
        return nil
    }
}
