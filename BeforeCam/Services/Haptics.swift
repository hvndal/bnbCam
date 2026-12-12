import UIKit

/// Centralized tactile feedback tuned for calm, precise camera and sealing interactions.
@MainActor
enum Haptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private static let selector = UISelectionFeedbackGenerator()
    private static let notifier = UINotificationFeedbackGenerator()

    static func prepare() {
        lightImpact.prepare()
        softImpact.prepare()
        mediumImpact.prepare()
        rigidImpact.prepare()
        selector.prepare()
        notifier.prepare()
    }

    /// Subtle click as viewfinder corners converge during the launch reveal.
    static func splashCorner() {
        softImpact.impactOccurred(intensity: 0.55)
    }

    /// Crisp tactile lock when the launch seal emblem finishes drawing.
    static func splashSeal() {
        mediumImpact.impactOccurred(intensity: 0.85)
    }

    /// Light detent when switching languages, plans, rooms, billing cycle, or zoom.
    static func selection() {
        selector.selectionChanged()
        selector.prepare()
    }

    /// Tactile button press for primary actions and camera FAB.
    static func tap() {
        lightImpact.impactOccurred(intensity: 0.72)
        lightImpact.prepare()
    }

    /// Barely-there touch as a finger lands on a main button; the action's own haptic follows on release.
    static func pressDown() {
        softImpact.impactOccurred(intensity: 0.42)
        softImpact.prepare()
    }

    /// Soft landing as a new screen settles into place.
    static func screenSettled() {
        lightImpact.impactOccurred(intensity: 0.38)
        lightImpact.prepare()
    }

    /// Gentle forward pulse when stepping through onboarding.
    static func stepAdvance() {
        softImpact.impactOccurred(intensity: 0.75)
        softImpact.prepare()
    }

    /// Mechanical camera shutter feel.
    static func shutter() {
        rigidImpact.impactOccurred(intensity: 0.95)
        rigidImpact.prepare()
    }

    /// Signature double-pulse when a photo or video is cryptographically sealed on device.
    static func sealConfirmed() {
        lightImpact.impactOccurred(intensity: 0.65)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(95))
            notifier.notificationOccurred(.success)
            notifier.prepare()
        }
    }

    static func success() {
        notifier.notificationOccurred(.success)
        notifier.prepare()
    }

    static func warning() {
        notifier.notificationOccurred(.warning)
        notifier.prepare()
    }

    static func error() {
        notifier.notificationOccurred(.error)
        notifier.prepare()
    }
}
