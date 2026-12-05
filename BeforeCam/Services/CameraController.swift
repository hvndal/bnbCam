import AVFoundation
import CoreLocation
import ImageIO
import SwiftUI
import UIKit

/// Wraps AVCaptureSession for still photos and short walkthrough videos.
/// The simulator has no camera: `isAvailable` is false there and the UI says so.
final class CameraController: NSObject, ObservableObject {
    enum Mode { case photo, video }

    @Published private(set) var isAvailable = false
    @Published private(set) var isAuthorized = false
    @Published private(set) var isRecording = false
    @Published var mode: Mode = .photo

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "beforecam.camera")
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private var configured = false
    private var photoContinuation: CheckedContinuation<Data, Error>?
    private var movieContinuation: CheckedContinuation<URL, Error>?
    private var pendingLocation: CLLocation?

    func start() async {
        let granted = await Self.requestAccess(for: .video)
        _ = await Self.requestAccess(for: .audio)
        await MainActor.run { self.isAuthorized = granted }
        guard granted else { return }
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured { self.configure() }
            if self.configured, !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    private static func requestAccess(for type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }

    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            DispatchQueue.main.async { self.isAvailable = false }
            return
        }
        session.addInput(input)

        if let mic = AVCaptureDevice.default(for: .audio),
           let audioInput = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(audioInput) {
            session.addInput(audioInput)
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality
        }
        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }
        configured = true
        DispatchQueue.main.async { self.isAvailable = true }
    }

    /// Takes one photo and returns the file bytes, with GPS written into the metadata.
    func capturePhoto(location: CLLocation?) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self, self.configured else {
                    continuation.resume(throwing: CameraError.unavailable)
                    return
                }
                self.photoContinuation = continuation
                self.pendingLocation = location
                let settings: AVCapturePhotoSettings
                if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                } else {
                    settings = AVCapturePhotoSettings()
                }
                settings.photoQualityPrioritization = .quality
                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    func startRecording() {
        sessionQueue.async { [weak self] in
            guard let self, self.configured, !self.movieOutput.isRecording else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
            DispatchQueue.main.async { self.isRecording = true }
        }
    }

    /// Stops the current recording and returns the finished file.
    func stopRecording() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self, self.movieOutput.isRecording else {
                    continuation.resume(throwing: CameraError.unavailable)
                    return
                }
                self.movieContinuation = continuation
                self.movieOutput.stopRecording()
            }
        }
    }

    enum CameraError: Error { case unavailable, noData }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let continuation = photoContinuation
        photoContinuation = nil
        if let error {
            continuation?.resume(throwing: error)
            return
        }
        let customizer = LocationMetadataCustomizer(location: pendingLocation)
        guard let data = photo.fileDataRepresentation(with: customizer) ?? photo.fileDataRepresentation() else {
            continuation?.resume(throwing: CameraError.noData)
            return
        }
        continuation?.resume(returning: data)
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async { self.isRecording = false }
        let continuation = movieContinuation
        movieContinuation = nil
        if let error, (error as NSError).userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool != true {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume(returning: outputFileURL)
        }
    }
}

/// Writes the GPS dictionary into the photo file at capture time, before hashing.
private final class LocationMetadataCustomizer: NSObject, AVCapturePhotoFileDataRepresentationCustomizer {
    let location: CLLocation?
    init(location: CLLocation?) { self.location = location }

    func replacementMetadata(for photo: AVCapturePhoto) -> [String: Any]? {
        guard let location, location.horizontalAccuracy >= 0 else { return nil }
        var metadata = photo.metadata
        let coordinate = location.coordinate
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy:MM:dd"
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.timeZone = TimeZone(identifier: "UTC")
        timeFormatter.dateFormat = "HH:mm:ss.SS"
        metadata[kCGImagePropertyGPSDictionary as String] = [
            kCGImagePropertyGPSLatitude as String: abs(coordinate.latitude),
            kCGImagePropertyGPSLatitudeRef as String: coordinate.latitude >= 0 ? "N" : "S",
            kCGImagePropertyGPSLongitude as String: abs(coordinate.longitude),
            kCGImagePropertyGPSLongitudeRef as String: coordinate.longitude >= 0 ? "E" : "W",
            kCGImagePropertyGPSAltitude as String: abs(location.altitude),
            kCGImagePropertyGPSAltitudeRef as String: location.altitude >= 0 ? 0 : 1,
            kCGImagePropertyGPSHPositioningError as String: location.horizontalAccuracy,
            kCGImagePropertyGPSDateStamp as String: formatter.string(from: location.timestamp),
            kCGImagePropertyGPSTimeStamp as String: timeFormatter.string(from: location.timestamp),
        ] as [String: Any]
        return metadata
    }
}

/// Live camera preview.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
