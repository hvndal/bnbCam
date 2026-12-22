import AVFoundation
import CoreLocation
import ImageIO
import SwiftUI
import UIKit

/// Wraps AVCaptureSession for still photos and short walkthrough videos with
/// ultra-wide / wide / tele zoom, flash/torch, front/back switching, and tap-to-focus.
final class CameraController: NSObject, ObservableObject {
    enum Mode { case photo, video }

    enum FlashMode: CaseIterable {
        case off, auto, on

        var next: FlashMode {
            switch self {
            case .off: return .auto
            case .auto: return .on
            case .on: return .off
            }
        }

        var symbol: String {
            switch self {
            case .off: return "bolt.slash.fill"
            case .auto: return "bolt.badge.automatic.fill"
            case .on: return "bolt.fill"
            }
        }

        var avPhotoMode: AVCaptureDevice.FlashMode {
            switch self {
            case .off: return .off
            case .auto: return .auto
            case .on: return .on
            }
        }
    }

    @Published private(set) var isAvailable = false
    @Published private(set) var isAuthorized = false
    @Published private(set) var isRecording = false
    @Published private(set) var isInterrupted = false
    @Published private(set) var hasSound = true
    @Published private(set) var isFrontCamera = false
    @Published private(set) var supportsUltraWide = false
    @Published private(set) var displayZoom: CGFloat = 1.0
    @Published var flashMode: FlashMode = .auto {
        didSet { syncTorchIfNeeded() }
    }
    @Published var mode: Mode = .photo {
        didSet {
            applyPreset()
            syncTorchIfNeeded()
        }
    }

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "beforecam.camera")
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var activeDevice: AVCaptureDevice?
    private var wideBaseZoom: CGFloat = 1.0
    private var configured = false
    // Only touched on sessionQueue.
    private var photoProcessors: [Int64: PhotoProcessor] = [:]
    private var recordingStarted: (@MainActor (Date, Double) -> Void)?
    private var recordingFinished: (@MainActor (RecordingResult) -> Void)?
    /// Keeps the controller alive until the movie file is closed, even if the screen is already gone.
    private var recordingKeepAlive: CameraController?
    private var stopRequested = false
    /// Stop was asked for before the first frame was written, when `isRecording` is still false.
    private var stopRecordingRequested = false
    private var observers: [NSObjectProtocol] = []

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    func start() async {
        let granted = await Self.requestAccess(for: .video)
        let sound = await Self.requestAccess(for: .audio)
        await MainActor.run {
            self.isAuthorized = granted
            self.hasSound = sound
        }
        guard granted else { return }
        observeSession()
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.stopRequested = false
            if !self.configured { self.configure(position: .back) }
            if self.configured, !self.session.isRunning { self.session.startRunning() }
        }
    }

    /// Closes the camera. Pictures being processed and a running recording are finished first:
    /// stopping the session under them is how captures used to get lost.
    func stop() {
        sessionQueue.async {
            self.stopRequested = true
            self.endRecording()
            self.finishStopIfIdle()
        }
    }

    /// Runs on sessionQueue.
    private func finishStopIfIdle() {
        guard stopRequested, photoProcessors.isEmpty, recordingFinished == nil else { return }
        setTorch(on: false)
        if session.isRunning { session.stopRunning() }
    }

    /// Phone calls, other camera apps and media resets. The recording itself is closed by AVFoundation and arrives
    /// through `onFinish`; this only keeps the screen honest and brings the picture back afterwards.
    private func observeSession() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        func observe(_ name: String, _ action: @escaping (CameraController) -> Void) {
            observers.append(center.addObserver(forName: Notification.Name(name), object: session, queue: .main) { [weak self] _ in
                guard let self else { return }
                action(self)
            })
        }
        observe("AVCaptureSessionWasInterruptedNotification") { $0.isInterrupted = true }
        observe("AVCaptureSessionInterruptionEndedNotification") { $0.isInterrupted = false }
        observe("AVCaptureSessionRuntimeErrorNotification") { camera in
            camera.sessionQueue.async {
                // After a reset AVFoundation may never answer. Fail these shots so the shutter works again.
                for processor in camera.photoProcessors.values { processor.abandon() }
                guard camera.configured, !camera.stopRequested, !camera.session.isRunning else { return }
                camera.session.startRunning()
            }
        }
    }

    func toggleCamera() {
        sessionQueue.async { [weak self] in
            guard let self, self.configured, self.recordingFinished == nil, self.photoProcessors.isEmpty else { return }
            let targetPosition: AVCaptureDevice.Position = self.isFrontCamera ? .back : .front
            guard let device = self.bestCamera(for: targetPosition),
                  let newInput = try? AVCaptureDeviceInput(device: device) else { return }

            self.setTorch(on: false)
            self.session.beginConfiguration()
            if let currentInput = self.videoInput {
                self.session.removeInput(currentInput)
            }
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.videoInput = newInput
                self.activeDevice = device
                self.configureZoomBaseline(for: device, position: targetPosition)
                self.applyPortraitRotation()
            } else if let previous = self.videoInput, self.session.canAddInput(previous) {
                self.session.addInput(previous)
            }
            self.session.commitConfiguration()

            let isFront = (targetPosition == .front)
            DispatchQueue.main.async {
                self.isFrontCamera = isFront
                self.displayZoom = 1.0
            }
            self.syncTorchIfNeeded()
        }
    }

    func setZoom(_ factor: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            let rawTarget = max(
                device.minAvailableVideoZoomFactor,
                min(device.maxAvailableVideoZoomFactor, self.wideBaseZoom * factor)
            )
            do {
                try device.lockForConfiguration()
                device.ramp(toVideoZoomFactor: rawTarget, withRate: 12.0)
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.displayZoom = factor
                }
            } catch {}
        }
    }

    func focus(at devicePoint: CGPoint) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                    if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    /// The .photo preset is for stills; video needs a movie preset or recording can fail or come out tiny.
    private func applyPreset() {
        let target: AVCaptureSession.Preset = mode == .video ? .high : .photo
        sessionQueue.async { [weak self] in
            guard let self, self.configured, !self.movieOutput.isRecording else { return }
            self.session.beginConfiguration()
            if self.session.canSetSessionPreset(target) { self.session.sessionPreset = target }
            self.session.commitConfiguration()
        }
    }

    private func syncTorchIfNeeded() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let shouldTorch = (self.mode == .video && self.flashMode == .on && !self.isFrontCamera)
            self.setTorch(on: shouldTorch)
        }
    }

    private func setTorch(on: Bool) {
        guard let device = activeDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if on && device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        } catch {}
    }

    private static func requestAccess(for type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }

    private func bestCamera(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .back {
            let preferred: [AVCaptureDevice.DeviceType] = [
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInWideAngleCamera
            ]
            for type in preferred {
                if let dev = AVCaptureDevice.default(type, for: .video, position: .back) {
                    return dev
                }
            }
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    private func configureZoomBaseline(for device: AVCaptureDevice, position: AVCaptureDevice.Position) {
        let isVirtualUltraWide = (position == .back) && (
            device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera
        )
        if isVirtualUltraWide, let firstSwitch = device.virtualDeviceSwitchOverVideoZoomFactors.first {
            let base = CGFloat(truncating: firstSwitch)
            wideBaseZoom = base
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = min(max(base, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
                device.unlockForConfiguration()
            } catch {}
            DispatchQueue.main.async { self.supportsUltraWide = true }
        } else {
            wideBaseZoom = 1.0
            DispatchQueue.main.async { self.supportsUltraWide = false }
        }
    }

    private func applyPortraitRotation() {
        for output in [photoOutput as AVCaptureOutput, movieOutput as AVCaptureOutput] {
            if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        }
    }

    private func configure(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo

        guard let camera = bestCamera(for: position),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            DispatchQueue.main.async { self.isAvailable = false }
            return
        }
        session.addInput(input)
        videoInput = input
        activeDevice = camera
        configureZoomBaseline(for: camera, position: position)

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
            // Fragments make a clip playable up to the last few seconds even if the app is killed while recording.
            movieOutput.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)
            // End the clip cleanly while there is still room to save it.
            movieOutput.minFreeDiskSpaceLimit = 200 * 1_024 * 1_024
        }
        // The app is portrait-only. Without this, files come out in the sensor's landscape orientation.
        applyPortraitRotation()
        configured = true
        DispatchQueue.main.async { self.isAvailable = true }
    }

    /// Takes one photo. The returned time is the moment of exposure, not the moment the file was ready.
    /// Several calls may overlap; each has its own processor, so no answer can be lost or mixed up.
    func capturePhoto(location: CLLocation?) async throws -> CapturedPhoto {
        try await withCheckedThrowingContinuation { continuation in
            // `self` is held on purpose: closing the camera must not cancel a picture already asked for.
            sessionQueue.async {
                guard self.configured, self.session.isRunning, !self.stopRequested else {
                    continuation.resume(throwing: CameraError.unavailable)
                    return
                }
                let settings: AVCapturePhotoSettings
                if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                } else {
                    settings = AVCapturePhotoSettings()
                }
                settings.photoQualityPrioritization = .quality
                let desiredFlash = self.flashMode.avPhotoMode
                if self.photoOutput.supportedFlashModes.contains(desiredFlash) {
                    settings.flashMode = desiredFlash
                }
                let id = settings.uniqueID
                let processor = PhotoProcessor(location: location) { result in
                    continuation.resume(with: result)
                    self.sessionQueue.async {
                        self.photoProcessors[id] = nil
                        self.finishStopIfIdle()
                    }
                }
                self.photoProcessors[id] = processor
                self.photoOutput.capturePhoto(with: settings, delegate: processor)
            }
        }
    }

    /// Starts recording straight into `url`. `onStart` gives the time of the first frame.
    /// `onFinish` runs exactly once however the recording ends: the stop button, a closed camera, a phone call,
    /// the app going to the background or a full disk.
    func startRecording(to url: URL, metadata: [AVMetadataItem],
                        onStart: @escaping @MainActor (Date, Double) -> Void,
                        onFinish: @escaping @MainActor (RecordingResult) -> Void) {
        sessionQueue.async {
            guard self.configured, self.session.isRunning, !self.stopRequested, !self.movieOutput.isRecording else {
                Task { @MainActor in onFinish(RecordingResult(usable: false, durationSeconds: 0)) }
                return
            }
            self.stopRecordingRequested = false
            self.recordingStarted = onStart
            self.recordingFinished = onFinish
            self.recordingKeepAlive = self
            self.movieOutput.metadata = metadata
            self.syncTorchIfNeeded()
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    /// Asks the recording to end. The file arrives through `onFinish`.
    func stopRecording() {
        sessionQueue.async { self.endRecording() }
    }

    /// Runs on sessionQueue.
    private func endRecording() {
        guard recordingFinished != nil else { return }
        stopRecordingRequested = true
        if movieOutput.isRecording { movieOutput.stopRecording() }
    }

    enum CameraError: LocalizedError {
        case unavailable, noData, lowStorage

        var errorDescription: String? {
            switch self {
            case .unavailable, .noData: return L("capture.interrupted")
            case .lowStorage: return L("capture.lowStorage")
            }
        }
    }
}

/// One finished photo: the camera's bytes and the moment of exposure.
struct CapturedPhoto {
    let data: Data
    let capturedAt: Date
    let systemUptime: Double
}

struct RecordingResult {
    /// The file on disk can be played, even if the recording was cut short.
    let usable: Bool
    let durationSeconds: Double
}

/// Delegate for a single photo. AVFoundation keeps only a weak reference, so the controller holds it until it is done.
private final class PhotoProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    private let location: CLLocation?
    private let completion: (Result<CapturedPhoto, Error>) -> Void
    private var exposedAt = Date()
    private var exposedUptime = ProcessInfo.processInfo.systemUptime
    private var data: Data?
    private var failure: Error?
    private let lock = NSLock()
    private var answered = false

    /// Answers the caller exactly once, whatever AVFoundation does.
    private func finish(_ result: Result<CapturedPhoto, Error>) {
        lock.lock()
        let first = !answered
        answered = true
        lock.unlock()
        if first { completion(result) }
    }

    func abandon() { finish(.failure(CameraController.CameraError.unavailable)) }

    init(location: CLLocation?, completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.location = location
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        exposedAt = Date()
        exposedUptime = ProcessInfo.processInfo.systemUptime
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error { failure = error }
        let customizer = LocationMetadataCustomizer(location: location)
        data = photo.fileDataRepresentation(with: customizer) ?? photo.fileDataRepresentation()
    }

    /// Always the last callback of a capture, including failed ones, so the caller is always answered.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let data, !data.isEmpty {
            finish(.success(CapturedPhoto(data: data, capturedAt: exposedAt, systemUptime: exposedUptime)))
        } else {
            finish(.failure(failure ?? error ?? CameraController.CameraError.noData))
        }
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL,
                    from connections: [AVCaptureConnection]) {
        let date = Date()
        let uptime = ProcessInfo.processInfo.systemUptime
        sessionQueue.async {
            let started = self.recordingStarted
            if self.stopRecordingRequested { self.movieOutput.stopRecording() }
            Task { @MainActor in
                self.isRecording = true
                started?(date, uptime)
            }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        // An error does not mean the clip is lost: a call or a full disk ends the recording early with a good file.
        let finishedCleanly = error == nil
            || (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
        let seconds = output.recordedDuration.seconds
        let result = RecordingResult(usable: finishedCleanly, durationSeconds: seconds.isFinite ? max(0, seconds) : 0)
        sessionQueue.async {
            let finished = self.recordingFinished
            self.recordingStarted = nil
            self.recordingFinished = nil
            Task { @MainActor in
                self.isRecording = false
                finished?(result)
            }
            self.finishStopIfIdle()
            self.recordingKeepAlive = nil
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

/// Live camera preview with tap-to-focus support.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var onTap: ((CGPoint, CGPoint) -> Void)? = nil

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    final class Coordinator: NSObject {
        var onTap: ((CGPoint, CGPoint) -> Void)?

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view as? PreviewView else { return }
            let location = recognizer.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: location)
            onTap?(location, devicePoint)
        }
    }

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator()
        coordinator.onTap = onTap
        return coordinator
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        context.coordinator.onTap = onTap
        if let connection = uiView.previewLayer.connection, connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }
}
