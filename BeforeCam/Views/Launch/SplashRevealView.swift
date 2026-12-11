import SwiftUI

/// Cinematic, unhurried launch reveal: viewfinder brackets converge, glass tile blooms,
/// seal checkmark draws in with a tactile lock haptic, and the wordmark glides into place.
struct SplashRevealView: View {
    var quickMode: Bool = false
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    @State private var glowVisible = false
    @State private var tileVisible = false
    @State private var cornersConverged = false
    @State private var circleVisible = false
    @State private var checkProgress: CGFloat = 0
    @State private var pulseExpanded = false
    @State private var wordmarkVisible = false
    @State private var taglineVisible = false
    @State private var fadingOut = false

    var body: some View {
        ZStack {
            AmbientCanvas(accent: BC.Color.brand, secondaryAccent: BC.Color.sealed)

            VStack(spacing: BC.Space.xl) {
                Spacer()

                // Hero emblem stage
                ZStack {
                    // Expanding concentric cryptographic seal ring
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [BC.Color.brand.opacity(0.55), BC.Color.sealed.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2
                        )
                        .frame(width: 132, height: 132)
                        .scaleEffect(pulseExpanded ? 1.82 : 0.85)
                        .opacity(pulseExpanded ? 0 : (circleVisible ? 0.65 : 0))

                    // Soft ambient radial bloom
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [BC.Color.brand.opacity(scheme == .dark ? 0.42 : 0.24), .clear],
                                center: .center,
                                startRadius: 8,
                                endRadius: 110
                            )
                        )
                        .frame(width: 220, height: 220)
                        .scaleEffect(glowVisible ? 1 : 0.55)
                        .opacity(glowVisible ? 1 : 0)

                    // Electric cobalt glass app-icon squircle
                    ZStack {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(BC.Color.brandGradient)
                            .frame(width: 112, height: 112)
                            .overlay(
                                RoundedRectangle(cornerRadius: 30, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [.white.opacity(0.28), .clear, .black.opacity(0.08)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 30, style: .continuous)
                                    .stroke(.white.opacity(0.32), lineWidth: 1.2)
                            )
                            .shadow(color: BC.Color.brand.opacity(0.38), radius: 26, y: 12)
                            .scaleEffect(tileVisible ? 1 : 0.72)
                            .opacity(tileVisible ? 1 : 0)

                        // Four signature viewfinder corner brackets converging inward
                        ViewfinderBracketsShape(cornerLength: 18, cornerRadius: 9)
                            .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                            .frame(width: 72, height: 72)
                            .scaleEffect(cornersConverged ? 1.0 : 1.38)
                            .opacity(cornersConverged ? 1 : 0)

                        // Center seal circle + drawn checkmark
                        ZStack {
                            Circle()
                                .fill(.white)
                                .frame(width: 36, height: 36)
                                .scaleEffect(circleVisible ? 1 : 0.25)
                                .opacity(circleVisible ? 1 : 0)

                            SealCheckmarkShape()
                                .trim(from: 0, to: checkProgress)
                                .stroke(BC.Color.brand, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                                .frame(width: 17, height: 13)
                        }
                    }
                }
                .frame(height: 180)

                // Wordmark & tagline
                VStack(spacing: BC.Space.sm) {
                    Text(verbatim: "BeforeCam")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .tracking(wordmarkVisible ? -0.4 : 3.2)
                        .foregroundStyle(BC.Color.labelPrimary)
                        .opacity(wordmarkVisible ? 1 : 0)
                        .offset(y: wordmarkVisible ? 0 : 14)

                    Text(verbatim: L("onboarding.welcome.title"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BC.Color.labelSecondary)
                        .multilineTextAlignment(.center)
                        .opacity(taglineVisible ? 1 : 0)
                        .offset(y: taglineVisible ? 0 : 10)

                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(BC.Color.sealed)
                        Text(verbatim: L("seal.sealedOnDevice"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(BC.Color.sealed)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(BC.Color.sealedSoft, in: Capsule())
                    .opacity(taglineVisible ? 1 : 0)
                    .scaleEffect(taglineVisible ? 1 : 0.9)
                    .padding(.top, 4)
                }
                .padding(.horizontal, BC.Space.xl)

                Spacer()
                Spacer()
            }
            .opacity(fadingOut ? 0 : 1)
            .scaleEffect(fadingOut ? 1.03 : 1)
        }
        .task {
            await runSequence()
        }
    }

    private func runSequence() async {
        Haptics.prepare()

        if reduceMotion {
            glowVisible = true
            tileVisible = true
            cornersConverged = true
            circleVisible = true
            checkProgress = 1
            wordmarkVisible = true
            taglineVisible = true
            try? await Task.sleep(for: .milliseconds(quickMode ? 650 : 1000))
            onFinished()
            return
        }

        let speed: Double = quickMode ? 0.62 : 1.0

        // Beat 1: Atmospheric glow & glass tile bloom
        try? await Task.sleep(for: .milliseconds(Int(140 * speed)))
        withAnimation(.easeOut(duration: 0.75 * speed)) {
            glowVisible = true
        }
        withAnimation(.spring(response: 0.72 * speed, dampingFraction: 0.82)) {
            tileVisible = true
        }

        // Beat 2: Viewfinder brackets smoothly converge inward
        try? await Task.sleep(for: .milliseconds(Int(260 * speed)))
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.72 * speed)) {
            cornersConverged = true
        }
        Haptics.splashCorner()

        // Beat 3: Seal disc pops & pulse ring radiates
        try? await Task.sleep(for: .milliseconds(Int(360 * speed)))
        withAnimation(.spring(response: 0.48 * speed, dampingFraction: 0.72)) {
            circleVisible = true
        }
        withAnimation(.easeOut(duration: 0.95 * speed)) {
            pulseExpanded = true
        }

        // Beat 4: Checkmark strokes smoothly across & locks with tactile seal haptic
        try? await Task.sleep(for: .milliseconds(Int(180 * speed)))
        withAnimation(.timingCurve(0.32, 0.0, 0.2, 1.0, duration: 0.45 * speed)) {
            checkProgress = 1
        }
        try? await Task.sleep(for: .milliseconds(Int(240 * speed)))
        Haptics.splashSeal()

        // Beat 5: Wordmark & tagline slow editorial reveal
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.72 * speed)) {
            wordmarkVisible = true
        }
        try? await Task.sleep(for: .milliseconds(Int(280 * speed)))
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.72 * speed)) {
            taglineVisible = true
        }

        // Let the brand moment breathe before dissolving cleanly
        try? await Task.sleep(for: .milliseconds(Int(950 * speed)))
        withAnimation(.easeInOut(duration: 0.36)) {
            fadingOut = true
        }
        try? await Task.sleep(for: .milliseconds(340))
        onFinished()
    }
}

/// The four signature rounded viewfinder corner brackets matching BeforeCam's app icon.
struct ViewfinderBracketsShape: Shape {
    var cornerLength: CGFloat = 18
    var cornerRadius: CGFloat = 9

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let l = min(cornerLength, min(rect.width, rect.height) * 0.35)
        let r = min(cornerRadius, l * 0.65)
        let x0 = rect.minX, x1 = rect.maxX
        let y0 = rect.minY, y1 = rect.maxY

        // Top-left
        p.move(to: CGPoint(x: x0, y: y0 + l))
        p.addLine(to: CGPoint(x: x0, y: y0 + r))
        p.addQuadCurve(to: CGPoint(x: x0 + r, y: y0), control: CGPoint(x: x0, y: y0))
        p.addLine(to: CGPoint(x: x0 + l, y: y0))

        // Top-right
        p.move(to: CGPoint(x: x1 - l, y: y0))
        p.addLine(to: CGPoint(x: x1 - r, y: y0))
        p.addQuadCurve(to: CGPoint(x: x1, y: y0 + r), control: CGPoint(x: x1, y: y0))
        p.addLine(to: CGPoint(x: x1, y: y0 + l))

        // Bottom-right
        p.move(to: CGPoint(x: x1, y: y1 - l))
        p.addLine(to: CGPoint(x: x1, y: y1 - r))
        p.addQuadCurve(to: CGPoint(x: x1 - r, y: y1), control: CGPoint(x: x1, y: y1))
        p.addLine(to: CGPoint(x: x1 - l, y: y1))

        // Bottom-left
        p.move(to: CGPoint(x: x0 + l, y: y1))
        p.addLine(to: CGPoint(x: x0 + r, y: y1))
        p.addQuadCurve(to: CGPoint(x: x0, y: y1 - r), control: CGPoint(x: x0, y: y1))
        p.addLine(to: CGPoint(x: x0, y: y1 - l))

        return p
    }
}

/// Crisp checkmark path for the animated seal emblem.
struct SealCheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.54))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY + rect.height * 0.88))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.94, y: rect.minY + rect.height * 0.12))
        return p
    }
}
