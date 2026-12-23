import SwiftUI

// Seal moment (spec 5.7), played over the camera preview after each successful capture.
// It is decorative and never blocks capture: it takes no touches and is hidden from VoiceOver.

/// Plays the seal moment each time `active` turns true: the ring draws, the seal check pops in, then everything fades.
/// The caller turns `active` off about 0.9 s later. With Reduce Motion on, only the check shows, with a 0.15 s fade.
struct SealMomentOverlay: View {
    var active: Bool

    var body: some View {
        ZStack {
            if active {
                SealMomentPlayback()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One playthrough. It is inserted when `active` turns true, so its state always starts from rest.
private struct SealMomentPlayback: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var ringProgress: CGFloat = 0
    @State private var badgeScale: CGFloat = 0.4
    @State private var badgeVisible = false
    @State private var fadingOut = false

    /// Spec `spring.seal` (response 0.30, damping 0.62): the check locks in with a small overshoot.
    private static let sealSpring = Animation.spring(response: 0.30, dampingFraction: 0.62)

    var body: some View {
        ZStack {
            if !reduceMotion {
                SealRing(progress: ringProgress, lineWidth: 6)
                    .frame(width: 112, height: 112)
                    .shadow(color: BC.Color.sealGlow.opacity(0.6), radius: 6)
            }

            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 60, weight: .semibold))
                .foregroundStyle(BC.Color.sealed)
                .shadow(color: BC.Color.sealed.opacity(0.45), radius: 12)
                .scaleEffect(reduceMotion ? 1 : badgeScale)
                .opacity(badgeVisible ? 1 : 0)
        }
        .opacity(fadingOut ? 0 : 1)
        .onAppear(perform: play)
    }

    private func play() {
        if reduceMotion {
            // Reduce Motion: the check cross-fades in over 0.15 s, with no ring and no scale.
            withAnimation(.easeOut(duration: 0.15)) { badgeVisible = true }
        } else {
            // 0 to 0.5 s: the ring draws. From 0.5 s: the check pops in on a spring.
            withAnimation(.easeOut(duration: 0.5)) { ringProgress = 1 }
            withAnimation(SealMomentPlayback.sealSpring.delay(0.5)) {
                badgeScale = 1
                badgeVisible = true
            }
        }
        // 0.7 to 0.9 s: everything fades out. CaptureView clears `active` at 0.9 s.
        withAnimation(.easeIn(duration: reduceMotion ? 0.15 : 0.2).delay(0.7)) { fadingOut = true }
    }
}
