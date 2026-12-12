import SwiftUI
import UIKit

/// Design tokens from the Figma "Color" and "Dimension" collections (Light / Dark modes).
enum BC {
    enum Color {
        static let bgPrimary = dynamic(light: 0xF4F5F8, dark: 0x000000)
        static let bgSecondary = dynamic(light: 0xFFFFFF, dark: 0x111318)
        static let bgGrouped = dynamic(light: 0xECEEF3, dark: 0x1A1D24)
        static let glassFill = dynamic(light: 0xFFFFFF, lightAlpha: 0.55, dark: 0x2A2E37, darkAlpha: 0.45)
        static let glassFillStrong = dynamic(light: 0xFFFFFF, lightAlpha: 0.82, dark: 0x22262E, darkAlpha: 0.78)
        static let glassStroke = dynamic(light: 0xFFFFFF, lightAlpha: 0.70, dark: 0xFFFFFF, darkAlpha: 0.14)
        static let labelPrimary = dynamic(light: 0x0B0D12, dark: 0xF5F6F8)
        static let labelSecondary = dynamic(light: 0x3C4150, lightAlpha: 0.78, dark: 0xEBEDF2, darkAlpha: 0.70)
        static let labelTertiary = dynamic(light: 0x3C4150, lightAlpha: 0.45, dark: 0xEBEDF2, darkAlpha: 0.40)
        static let brand = dynamic(light: 0x2D5BFF, dark: 0x5B82FF)
        static let brandDeep = dynamic(light: 0x1A43E0, dark: 0x3C64EB)
        static let brandSoft = dynamic(light: 0x2D5BFF, lightAlpha: 0.12, dark: 0x5B82FF, darkAlpha: 0.22)
        static let sealed = dynamic(light: 0x12A15A, dark: 0x30D17C)
        static let sealedSoft = dynamic(light: 0x12A15A, lightAlpha: 0.13, dark: 0x30D17C, darkAlpha: 0.20)
        static let warning = dynamic(light: 0xE08600, dark: 0xFFB340)
        static let warningSoft = dynamic(light: 0xE08600, lightAlpha: 0.14, dark: 0xFFB340, darkAlpha: 0.20)
        static let danger = dynamic(light: 0xE5322D, dark: 0xFF5F57)
        static let dangerSoft = dynamic(light: 0xE5322D, lightAlpha: 0.12, dark: 0xFF5F57, darkAlpha: 0.20)
        static let separator = dynamic(light: 0x3C4150, lightAlpha: 0.14, dark: 0xFFFFFF, darkAlpha: 0.12)

        static var brandGradient: LinearGradient {
            LinearGradient(
                colors: [
                    SwiftUI.Color(uiColor: UIColor(hex: 0x4E7BFF)),
                    SwiftUI.Color(uiColor: UIColor(hex: 0x2D5BFF)),
                    SwiftUI.Color(uiColor: UIColor(hex: 0x1C45E5))
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }

        /// The App Store screenshot backdrop (sampled from fastlane/screenshots/en-US/1_iphone69.jpg):
        /// bright cobalt in the top-left corner falling to deep navy in the bottom-right.
        static var storeGradient: LinearGradient {
            LinearGradient(
                colors: [
                    SwiftUI.Color(uiColor: UIColor(hex: 0x2A4DF3)),
                    SwiftUI.Color(uiColor: UIColor(hex: 0x203BC0)),
                    SwiftUI.Color(uiColor: UIColor(hex: 0x152680)),
                    SwiftUI.Color(uiColor: UIColor(hex: 0x0D144A))
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }

        /// Solid stand-in for the gradient's middle, used by the system launch screen so there is no flash.
        static let storeMid = SwiftUI.Color(uiColor: UIColor(hex: 0x203BC0))

        private static func dynamic(light: UInt32, lightAlpha: CGFloat = 1, dark: UInt32, darkAlpha: CGFloat = 1) -> SwiftUI.Color {
            SwiftUI.Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark ? UIColor(hex: dark, alpha: darkAlpha) : UIColor(hex: light, alpha: lightAlpha)
            })
        }
    }

    enum Space {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let sm: CGFloat = 10
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 34
    }

    enum Motion {
        /// Unhurried editorial reveal curve used across splash, language, onboarding, and paywall.
        static let slowReveal = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.78)
        static let gentleSpring = Animation.spring(response: 0.56, dampingFraction: 0.84)
        static let snappySpring = Animation.spring(response: 0.34, dampingFraction: 0.78)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - Liquid Glass with a fallback

/// Liquid Glass on iOS 26+, a luminous material on earlier systems. Respects Reduce Transparency.
struct GlassCard: ViewModifier {
    var radius: CGFloat = BC.Radius.lg
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if reduceTransparency {
            content.background(BC.Color.bgSecondary, in: shape)
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(BC.Color.glassStroke, lineWidth: 1))
        }
    }
}

/// A plain elevated card used inside lists and scroll views.
struct SurfaceCard: ViewModifier {
    var radius: CGFloat = BC.Radius.md
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(BC.Color.bgSecondary, in: shape)
            .overlay(shape.stroke(BC.Color.separator.opacity(0.45), lineWidth: 0.5))
    }
}

/// Unhurried staggered fade + vertical glide reveal respecting Reduce Motion.
struct SoftReveal: ViewModifier {
    let visible: Bool
    var delay: Double = 0
    var offsetY: CGFloat = 18
    var scale: CGFloat = 0.98
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: (visible || reduceMotion) ? 0 : offsetY)
            .scaleEffect((visible || reduceMotion) ? 1 : scale)
            .animation(
                reduceMotion ? .easeOut(duration: 0.2) : BC.Motion.slowReveal.delay(delay),
                value: visible
            )
    }
}

extension View {
    func glassCard(radius: CGFloat = BC.Radius.lg) -> some View { modifier(GlassCard(radius: radius)) }
    func surfaceCard(radius: CGFloat = BC.Radius.md) -> some View { modifier(SurfaceCard(radius: radius)) }
    func softReveal(_ visible: Bool, delay: Double = 0, offsetY: CGFloat = 18, scale: CGFloat = 0.98) -> some View {
        modifier(SoftReveal(visible: visible, delay: delay, offsetY: offsetY, scale: scale))
    }
}

/// Tactile primary filled button in luminous brand blue with spring press response.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                Capsule()
                    .fill(BC.Color.brandGradient)
                    .shadow(color: BC.Color.brand.opacity(isEnabled ? (configuration.isPressed ? 0.14 : 0.30) : 0),
                            radius: configuration.isPressed ? 6 : 14,
                            y: configuration.isPressed ? 2 : 6)
            )
            .overlay(
                Capsule()
                    .stroke(.white.opacity(0.22), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.92 : 1) : 0.48)
            .animation(BC.Motion.snappySpring, value: configuration.isPressed)
    }
}

/// Subtle secondary tactile pill button.
struct SecondaryPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BC.Color.labelPrimary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(BC.Color.bgSecondary, in: Capsule())
            .overlay(Capsule().stroke(BC.Color.separator, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(BC.Motion.snappySpring, value: configuration.isPressed)
    }
}

/// Presents frosted-glass 3D illustrations cleanly in both Light and Dark appearances.
struct IllustrationStage: View {
    let imageName: String
    var size: CGFloat = 220
    var floating: Bool = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floatUp = false

    var body: some View {
        ZStack {
            // Subtle ambient radial halo behind the glass artwork
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            BC.Color.brand.opacity(scheme == .dark ? 0.28 : 0.16),
                            BC.Color.sealed.opacity(scheme == .dark ? 0.14 : 0.08),
                            .clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: size * 0.68
                    )
                )
                .frame(width: size * 1.25, height: size * 1.25)

            Image(imageName)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.20, style: .continuous)
                        .stroke(
                            scheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.8),
                            lineWidth: 1
                        )
                )
                .shadow(color: BC.Color.brand.opacity(scheme == .dark ? 0.24 : 0.12), radius: 22, y: 12)
                .offset(y: (floating && !reduceMotion && floatUp) ? -6 : 4)
        }
        .onAppear {
            guard floating, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) {
                floatUp = true
            }
        }
    }
}

/// Atmospheric ambient background used on Splash, Language Picker, Onboarding, and Paywall.
struct AmbientCanvas: View {
    var accent: Color = BC.Color.brand
    var secondaryAccent: Color = BC.Color.sealed
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            BC.Color.bgPrimary.ignoresSafeArea()
            RadialGradient(
                colors: [
                    accent.opacity(scheme == .dark ? 0.22 : 0.12),
                    .clear
                ],
                center: UnitPoint(x: 0.5, y: 0.16),
                startRadius: 20,
                endRadius: 340
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [
                    secondaryAccent.opacity(scheme == .dark ? 0.12 : 0.07),
                    .clear
                ],
                center: UnitPoint(x: 0.85, y: 0.78),
                startRadius: 10,
                endRadius: 280
            )
            .ignoresSafeArea()
        }
    }
}

/// Small coloured status pill, e.g. "Sealed".
struct StatusPill: View {
    enum Tone { case sealed, warning, danger, brand, neutral }
    let label: Text
    var systemImage: String? = nil
    var tone: Tone = .sealed

    init(text: LocalizedStringKey, systemImage: String? = nil, tone: Tone = .sealed) {
        self.label = Text(text)
        self.systemImage = systemImage
        self.tone = tone
    }

    init(verbatim: String, systemImage: String? = nil, tone: Tone = .sealed) {
        self.label = Text(verbatim: verbatim)
        self.systemImage = systemImage
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage) }
            label
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .foregroundStyle(foreground)
        .background(background, in: Capsule())
    }

    private var foreground: Color {
        switch tone {
        case .sealed: BC.Color.sealed
        case .warning: BC.Color.warning
        case .danger: BC.Color.danger
        case .brand: BC.Color.brand
        case .neutral: BC.Color.labelSecondary
        }
    }

    private var background: Color {
        switch tone {
        case .sealed: BC.Color.sealedSoft
        case .warning: BC.Color.warningSoft
        case .danger: BC.Color.dangerSoft
        case .brand: BC.Color.brandSoft
        case .neutral: BC.Color.bgGrouped
        }
    }
}

/// Native iOS Settings–style squircle badge with centered white SF Symbol.
struct SettingsIconBadge: View {
    let symbol: String
    var tint: Color = BC.Color.brand

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 29, height: 29)
            .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// User-selectable color appearance mode (defaults to Automatic).
enum AppAppearance: String, CaseIterable, Identifiable {
    case automatic, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .automatic: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Product page language (App Store screenshots brought inside the app)

/// Full-bleed cobalt-to-navy backdrop exactly like the App Store screenshots.
struct StoreBackdrop: View {
    var body: some View {
        BC.Color.storeGradient.ignoresSafeArea()
    }
}

/// White bold headline + softer subtitle, set the way the screenshot captions are.
struct StoreHeadline: View {
    let title: String
    var subtitle: String? = nil
    var alignment: TextAlignment = .center

    var body: some View {
        VStack(spacing: BC.Space.xs) {
            Text(verbatim: title)
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(.white)
            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(alignment)
    }
}

/// White primary capsule used on the blue backdrop (the screenshot's blue button, inverted for contrast).
struct OnBlueButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(BC.Color.brandDeep)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Capsule().fill(.white))
            .shadow(color: .black.opacity(configuration.isPressed ? 0.10 : 0.22), radius: configuration.isPressed ? 4 : 12, y: configuration.isPressed ? 2 : 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(BC.Motion.snappySpring, value: configuration.isPressed)
    }
}

/// The green "Sealed" shield pill from the screenshots, readable on photos and on white.
struct SealedBadge: View {
    var text: String = L("seal.sealed")

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark.shield.fill")
            Text(verbatim: text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(BC.Color.sealed)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.white.opacity(0.94), in: Capsule())
        .overlay(Capsule().stroke(BC.Color.sealed.opacity(0.35), lineWidth: 1))
    }
}

/// The monospaced time / GPS / device stamp from the camera screenshot.
struct ProofStampStrip: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(verbatim: line)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.black.opacity(0.48), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Light-blue rounded icon tile from the permissions screenshot.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(BC.Color.brand)
            .frame(width: size, height: size)
            .background(BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
    }
}
