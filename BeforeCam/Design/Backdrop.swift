import SwiftUI
import UIKit

// Gradient, grain and seal primitives for the December 2026 overhaul (spec section 3).
// Everything here is decorative: each view is hidden from accessibility, and the grain never takes touches.

/// Full-bleed brand backdrop.
/// `.hero` is the iOS 18 mesh for launch, onboarding, the paywall header and empty states.
/// `.canvas` is the adaptive app background. Mesh points are fixed; this version has no drift.
/// Grain is not included: stack `GrainOverlay()` above it where a screen needs it.
/// With Reduce Transparency on, it fills with `BC.Color.bgPrimary` and draws no gradient.
struct BCBackdrop: View {
    enum Kind {
        case hero
        case canvas
    }

    var kind: Kind
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    // Explicit, because the synthesised memberwise initialiser is private when a stored property is private.
    init(kind: Kind = .canvas) {
        self.kind = kind
    }

    var body: some View {
        Group {
            if reduceTransparency {
                BC.Color.bgPrimary
            } else if kind == .hero {
                heroLayers
            } else {
                canvasLayers
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Nine points, row-major, from spec 3.2. The corners and edges are fixed.
    private static let heroPoints: [SIMD2<Float>] = [
        SIMD2<Float>(0, 0), SIMD2<Float>(0.5, 0), SIMD2<Float>(1, 0),
        SIMD2<Float>(0, 0.5), SIMD2<Float>(0.5, 0.5), SIMD2<Float>(1, 0.5),
        SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1)
    ]

    /// Row-major colours from spec 3.2. The 0.9 centre sits on an opaque royalDeep base, so nothing behind shows through.
    private var heroColors: [SwiftUI.Color] {
        [
            BC.Color.royalLift, BC.Color.royal, BC.Color.royalDeep,
            BC.Color.royal, BC.Color.royalLift.opacity(0.9), BC.Color.ink,
            BC.Color.royalDeep, BC.Color.ink, BC.Color.royalDeep
        ]
    }

    private var heroLayers: some View {
        ZStack {
            BC.Color.royalDeep
            MeshGradient(width: 3, height: 3, points: BCBackdrop.heroPoints, colors: heroColors)
            // Ember bloom in the bottom-right corner at 0.35 opacity (spec 3.2). Its radius is not in the spec.
            RadialGradient(
                colors: [BC.Color.ember.opacity(0.35), SwiftUI.Color.clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 380
            )
        }
    }

    private var canvasLayers: some View {
        ZStack {
            if scheme == .dark {
                // Spec 3.2 dark stops. 090C1F and 05081A are the dark values of bgPrimary and royalDeep.
                LinearGradient(
                    colors: [SwiftUI.Color(uiColor: UIColor(hex: 0x0E1330)), BC.Color.bgPrimary, BC.Color.royalDeep],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [BC.Color.royalLift.opacity(0.22), SwiftUI.Color.clear],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 520
                )
            } else {
                LinearGradient(
                    colors: [BC.Color.oatLight, BC.Color.cream, BC.Color.oat],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [BC.Color.ember.opacity(0.07), SwiftUI.Color.clear],
                    center: .bottomTrailing,
                    startRadius: 0,
                    endRadius: 420
                )
            }
        }
    }
}

/// Tiled noise over a gradient, so dark blues do not band on 8-bit screens (spec 3.3, rule 3).
/// Overlay blend, alpha 0.05 in light and 0.07 in dark (spec 3.3). It never takes touches.
struct GrainOverlay: View {
    @Environment(\.colorScheme) private var scheme

    init() {}

    var body: some View {
        Image("GrainTile")
            .resizable(resizingMode: .tile)
            .blendMode(.overlay)
            .opacity(scheme == .dark ? 0.07 : 0.05)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Success ring for the seal moment. A circle trimmed to `progress` (0 to 1), stroked with a
/// sealGlow, sealed, sealGlow sweep, starting at 12 o'clock with round caps.
/// Changes to `progress` animate with `BC.Motion.gentleSpring`.
struct SealRing: View {
    var progress: CGFloat
    var lineWidth: CGFloat

    init(progress: CGFloat, lineWidth: CGFloat = 6) {
        self.progress = progress
        self.lineWidth = lineWidth
    }

    private var clamped: CGFloat {
        min(max(progress, 0), 1)
    }

    var body: some View {
        Circle()
            .trim(from: 0, to: clamped)
            .stroke(
                AngularGradient(
                    colors: [BC.Color.sealGlow, BC.Color.sealed, BC.Color.sealGlow],
                    center: .center,
                    startAngle: .degrees(0),
                    endAngle: .degrees(360)
                ),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            // Rotating the finished ring moves the trim start and the gradient start to 12 o'clock together.
            .rotationEffect(.degrees(-90))
            .animation(BC.Motion.gentleSpring, value: clamped)
            .accessibilityHidden(true)
    }
}
