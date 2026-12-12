import SwiftUI

/// Short launch (about 0.9 s): the app-icon emblem settles on the App Store screenshot backdrop,
/// the seal check draws while the on-device signing key is warmed up (the readiness check),
/// one light haptic confirms it, and the app moves on. Fast enough that repeat users never wait.
struct SplashRevealView: View {
    /// Repeat launches use a slightly shorter hold.
    var quickMode: Bool = false
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tileVisible = false
    @State private var cornersConverged = false
    @State private var circleVisible = false
    @State private var checkProgress: CGFloat = 0
    @State private var wordmarkVisible = false
    @State private var ready = false
    @State private var fadingOut = false

    var body: some View {
        ZStack {
            StoreBackdrop()

            VStack(spacing: BC.Space.lg) {
                Spacer()

                emblem

                VStack(spacing: BC.Space.xs) {
                    Text(verbatim: "BeforeCam")
                        .font(.system(size: 34, weight: .bold))
                        .tracking(-0.4)
                        .foregroundStyle(.white)
                        .opacity(wordmarkVisible ? 1 : 0)
                        .offset(y: wordmarkVisible ? 0 : 8)

                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                        Text(verbatim: L("launch.ready"))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .opacity(ready ? 1 : 0)
                    .accessibilityHidden(!ready)
                }

                Spacer()
                Spacer()
            }
            .opacity(fadingOut ? 0 : 1)
            .scaleEffect(fadingOut ? 1.02 : 1)
        }
        .task { await runSequence() }
    }

    /// The app icon, drawn live: glass tile, white viewfinder corners, white seal disc and blue check.
    private var emblem: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(BC.Color.brandGradient)
                .frame(width: 104, height: 104)
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(.white.opacity(0.35), lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.28), radius: 22, y: 12)
                .scaleEffect(tileVisible ? 1 : 0.82)
                .opacity(tileVisible ? 1 : 0)

            ViewfinderBracketsShape(cornerLength: 17, cornerRadius: 8)
                .stroke(.white, style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
                .frame(width: 66, height: 66)
                .scaleEffect(cornersConverged ? 1 : 1.3)
                .opacity(cornersConverged ? 1 : 0)

            ZStack {
                Circle()
                    .fill(.white)
                    .frame(width: 33, height: 33)
                    .scaleEffect(circleVisible ? 1 : 0.3)
                    .opacity(circleVisible ? 1 : 0)
                SealCheckmarkShape()
                    .trim(from: 0, to: checkProgress)
                    .stroke(BC.Color.brand, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .frame(width: 15, height: 12)
            }
        }
        .frame(height: 130)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "BeforeCam"))
    }

    private func runSequence() async {
        Haptics.prepare()
        // Readiness check: load the on-device signing key now so the first photo seals instantly.
        let warm = Task.detached(priority: .userInitiated) { SecureEnclaveSigner.warmUp() }

        if reduceMotion {
            tileVisible = true; cornersConverged = true; circleVisible = true; checkProgress = 1; wordmarkVisible = true
            _ = await warm.value
            ready = true
            Haptics.tap()
            try? await Task.sleep(for: .milliseconds(quickMode ? 450 : 600))
            onFinished()
            return
        }

        // 0.00 s: tile and corners settle together.
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            tileVisible = true
            cornersConverged = true
        }
        // 0.22 s: seal disc, then the check draws.
        try? await Task.sleep(for: .milliseconds(220))
        withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) { circleVisible = true }
        withAnimation(.easeOut(duration: 0.24).delay(0.06)) { checkProgress = 1 }
        withAnimation(.easeOut(duration: 0.28).delay(0.08)) { wordmarkVisible = true }

        // 0.52 s: readiness confirmed with one light tap.
        try? await Task.sleep(for: .milliseconds(300))
        _ = await warm.value
        withAnimation(.easeOut(duration: 0.18)) { ready = true }
        Haptics.tap()

        // Hold briefly, then dissolve. Total about 0.9 s (0.8 s on repeat launches).
        try? await Task.sleep(for: .milliseconds(quickMode ? 160 : 240))
        withAnimation(.easeIn(duration: 0.14)) { fadingOut = true }
        try? await Task.sleep(for: .milliseconds(140))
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
