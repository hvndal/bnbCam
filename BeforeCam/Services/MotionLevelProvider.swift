import Combine
import CoreMotion
import Foundation

/// Tracks live camera roll angle using CoreMotion so users can shoot straight, level evidence photos.
/// Snaps `isLevel` within ±1.25° and emits a subtle micro-haptic on lock.
@MainActor
final class MotionLevelProvider: ObservableObject {
    @Published private(set) var rollDegrees: Double = 0
    @Published private(set) var isLevel: Bool = false
    @Published private(set) var isAvailable: Bool = false
    /// Device attitude at the latest sample, saved with each capture. Not published: nothing draws from them.
    private(set) var attitudePitchDegrees: Double?
    private(set) var attitudeRollDegrees: Double?

    private let manager = CMMotionManager()
    private var wasLevel = false

    func start() {
        guard manager.isDeviceMotionAvailable else {
            isAvailable = false
            return
        }
        isAvailable = true
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            let angleRad = atan2(gravity.x, -gravity.y)
            let deg = angleRad * 180.0 / .pi
            let clamped = max(-45, min(45, deg))
            let smoothed = self.rollDegrees * 0.65 + clamped * 0.35
            let nowLevel = abs(smoothed) <= 1.25 && abs(gravity.z) < 0.78
            if nowLevel && !self.wasLevel {
                Haptics.selection()
            }
            self.wasLevel = nowLevel
            if let attitude = motion?.attitude {
                self.attitudePitchDegrees = attitude.pitch * 180.0 / .pi
                self.attitudeRollDegrees = attitude.roll * 180.0 / .pi
            }
            self.rollDegrees = smoothed
            self.isLevel = nowLevel
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        wasLevel = false
        isLevel = false
        attitudePitchDegrees = nil
        attitudeRollDegrees = nil
    }
}
