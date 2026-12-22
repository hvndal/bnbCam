import AVFoundation
import CoreImage
import UIKit

/// Makes the time-stamped copy of a recording: the wall clock runs on every frame, with place, property and
/// record number under it. The recording itself is never opened for writing, so the sealed file stays as shot.
enum VideoStamper {
    struct Stamp {
        /// Time of the first frame.
        let start: Date
        let timeZoneID: String
        let title: String
        let place: String?
        let footer: String
    }

    enum StampError: Error { case exportUnavailable }

    static func duration(of url: URL) async -> Double? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let time = try? await AVURLAsset(url: url).load(.duration) else { return nil }
        return time.seconds.isFinite && time.seconds > 0 ? time.seconds : nil
    }

    static func render(_ source: URL, stamp: Stamp, to destination: URL) async throws {
        let asset = AVURLAsset(url: source)
        let renderer = StampRenderer(stamp: stamp)
        // The filter handler receives frames already turned upright, so the stamp is always at the bottom.
        let composition: AVMutableVideoComposition = try await withCheckedThrowingContinuation { continuation in
            AVMutableVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: { request in
                let frame = request.sourceImage
                let overlay = renderer.overlay(at: request.compositionTime.seconds, frame: frame.extent)
                request.finish(with: overlay.composited(over: frame).cropped(to: frame.extent), context: nil)
            }, completionHandler: { composition, error in
                if let composition {
                    continuation.resume(returning: composition)
                } else {
                    continuation.resume(throwing: error ?? StampError.exportUnavailable)
                }
            })
        }
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw StampError.exportUnavailable
        }
        export.videoComposition = composition
        export.metadata = metadata(start: stamp.start, latitude: nil, longitude: nil)
        try? FileManager.default.removeItem(at: destination)
        try await export.export(to: destination, as: .mp4)
    }

    /// Creation time and place written into the movie file itself.
    static func metadata(start: Date, latitude: Double?, longitude: Double?) -> [AVMetadataItem] {
        func item(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            item.value = value as NSString
            item.dataType = kCMMetadataBaseDataType_UTF8 as String
            return item
        }
        var items = [
            item(.quickTimeMetadataCreationDate, Sealer.iso8601.string(from: start)),
            item(.quickTimeMetadataSoftware, DeviceInfo.appVersion),
        ]
        if let latitude, let longitude {
            items.append(item(.quickTimeMetadataLocationISO6709,
                              String(format: "%+09.5f%+010.5f/", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)))
        }
        return items
    }
}

/// Draws the stamp once per second of video and reuses it for every frame in between.
private final class StampRenderer: @unchecked Sendable {
    private let stamp: VideoStamper.Stamp
    private let lock = NSLock()
    private var cachedSecond = -1
    private var cachedSize = CGSize.zero
    private var cached = CIImage.empty()

    init(stamp: VideoStamper.Stamp) { self.stamp = stamp }

    func overlay(at seconds: Double, frame: CGRect) -> CIImage {
        lock.lock()
        defer { lock.unlock() }
        // Change the picture when the wall clock ticks, not when the clip's own seconds do.
        let base = stamp.start.timeIntervalSince1970
        let second = Int((base + max(0, seconds)).rounded(.down)) - Int(base.rounded(.down))
        if second != cachedSecond || frame.size != cachedSize {
            cachedSecond = second
            cachedSize = frame.size
            cached = draw(offset: max(0, seconds), frame: frame)
        }
        return cached
    }

    private func draw(offset: Double, frame: CGRect) -> CIImage {
        let short = min(frame.width, frame.height)
        let pad = (short * 0.028).rounded()
        let inner = (short * 0.022).rounded()
        let width = frame.width - pad * 2
        let clock = VideoStampText.clockLine(start: stamp.start, offset: offset, timeZoneID: stamp.timeZoneID)

        var lines: [(String, UIFont, UIColor)] = [
            (stamp.title, .systemFont(ofSize: max(12, short * 0.024), weight: .bold), UIColor(hex: 0x30D17C)),
            (clock, .monospacedSystemFont(ofSize: max(14, short * 0.036), weight: .bold), .white),
        ]
        let small = UIFont.monospacedSystemFont(ofSize: max(10, short * 0.019), weight: .medium)
        if let place = stamp.place { lines.append((place, small, UIColor.white.withAlphaComponent(0.92))) }
        lines.append((stamp.footer, small, UIColor.white.withAlphaComponent(0.84)))

        let gap = short * 0.007
        let heights = lines.map { ceil($0.1.lineHeight) }
        let height = inner * 2 + heights.reduce(0, +) + gap * CGFloat(lines.count - 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail

        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in
            let card = CGRect(x: 0, y: 0, width: width, height: height)
            UIColor(red: 0.04, green: 0.06, blue: 0.10, alpha: 0.72).setFill()
            UIBezierPath(roundedRect: card, cornerRadius: short * 0.022).fill()
            var y = inner
            for (index, line) in lines.enumerated() {
                (line.0 as NSString).draw(
                    in: CGRect(x: inner, y: y, width: width - inner * 2, height: heights[index]),
                    withAttributes: [.font: line.1, .foregroundColor: line.2, .paragraphStyle: style]
                )
                y += heights[index] + gap
            }
        }
        guard let cgImage = image.cgImage else { return CIImage.empty() }
        // Core Image counts from the bottom left.
        return CIImage(cgImage: cgImage)
            .transformed(by: CGAffineTransform(translationX: frame.minX + pad, y: frame.minY + pad))
    }
}
