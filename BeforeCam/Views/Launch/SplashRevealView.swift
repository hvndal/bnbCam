import SwiftUI

/// Short launch (about 0.9 s): the painted app icon settles on the royal blue backdrop,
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
            // The launch moment gets the full hero: drifting mesh, ember bloom and grain. No fade-in, since
            // the system launch screen is already royal and the first frame must not flash.
            ZStack {
                BCBackdrop(kind: .hero, animatesIn: false)
                GrainOverlay()
            }

            VStack(spacing: BC.Space.lg) {
                Spacer()

                emblem

                VStack(spacing: BC.Space.xs) {
                    // The name and "For rental proofs" are part of the painted icon above.
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                        Text(verbatim: L("launch.ready"))
                    }
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(BC.Color.cream)
                    .opacity(ready ? 1 : 0)
                    .offset(y: wordmarkVisible ? 0 : 8)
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

    /// The painted app icon settles in, then a small seal disc lands on its corner and the check draws.
    private var emblem: some View {
        ZStack(alignment: .bottomTrailing) {
            Image("BrandMark")
                .resizable()
                .scaledToFit()
                .frame(width: 148, height: 148)
                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .stroke(BC.Color.oat.opacity(0.55), lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.30), radius: 22, y: 12)
                .scaleEffect(tileVisible ? (cornersConverged ? 1 : 1.04) : 0.82)
                .opacity(tileVisible ? 1 : 0)

            ZStack {
                Circle()
                    .fill(BC.Color.cream)
                    .frame(width: 38, height: 38)
                    .overlay(Circle().stroke(BC.Color.royal, lineWidth: 3))
                    .scaleEffect(circleVisible ? 1 : 0.3)
                    .opacity(circleVisible ? 1 : 0)
                SealCheckmarkShape()
                    .trim(from: 0, to: checkProgress)
                    .stroke(BC.Color.royal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .frame(width: 15, height: 12)
            }
            .offset(x: 10, y: 10)
        }
        .frame(height: 170)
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
