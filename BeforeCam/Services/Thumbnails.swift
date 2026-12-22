import AVFoundation
import ImageIO
import UIKit

/// Downsampled images for lists, the compare view and the PDF. Originals are never modified.
enum Thumbnails {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(for capture: Capture, maxPixel: CGFloat) -> UIImage? {
        let url = capture.kind == .video ? capture.presentationURL : capture.fileURL
        let key = "\(url.lastPathComponent)-\(Int(maxPixel))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image: UIImage?
        switch capture.kind {
        case .photo: image = photo(at: url, maxPixel: maxPixel)
        case .video: image = videoFrame(at: url, maxPixel: maxPixel)
        }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    static func photo(at url: URL, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    static func videoFrame(at url: URL, maxPixel: CGFloat) -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
        guard let cgImage = try? generator.copyCGImage(at: .zero, actualTime: nil) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
