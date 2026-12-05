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
        static let brandSoft = dynamic(light: 0x2D5BFF, lightAlpha: 0.12, dark: 0x5B82FF, darkAlpha: 0.22)
        static let sealed = dynamic(light: 0x12A15A, dark: 0x30D17C)
        static let sealedSoft = dynamic(light: 0x12A15A, lightAlpha: 0.13, dark: 0x30D17C, darkAlpha: 0.20)
        static let warning = dynamic(light: 0xE08600, dark: 0xFFB340)
        static let warningSoft = dynamic(light: 0xE08600, lightAlpha: 0.14, dark: 0xFFB340, darkAlpha: 0.20)
        static let danger = dynamic(light: 0xE5322D, dark: 0xFF5F57)
        static let dangerSoft = dynamic(light: 0xE5322D, lightAlpha: 0.12, dark: 0xFF5F57, darkAlpha: 0.20)
        static let separator = dynamic(light: 0x3C4150, lightAlpha: 0.14, dark: 0xFFFFFF, darkAlpha: 0.12)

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

/// Liquid Glass on iOS 26, a material on earlier systems. Respects Reduce Transparency.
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

/// A plain card used inside lists and scroll views.
struct SurfaceCard: ViewModifier {
    var radius: CGFloat = BC.Radius.md
    func body(content: Content) -> some View {
        content
            .background(BC.Color.bgSecondary, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func glassCard(radius: CGFloat = BC.Radius.lg) -> some View { modifier(GlassCard(radius: radius)) }
    func surfaceCard(radius: CGFloat = BC.Radius.md) -> some View { modifier(SurfaceCard(radius: radius)) }
}

/// Primary filled button in brand blue.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(BC.Color.brand, in: Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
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
        .padding(.horizontal, 8)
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
