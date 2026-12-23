import SwiftUI

// Liquid Glass for controls that float over the live camera picture.
// iOS 26 and later draw real glass; earlier systems get a dark material; Reduce Transparency gets a near-solid fill.

struct CameraGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    /// Marks a control as switched on. Leave nil for the neutral glass.
    var tint: Color?
    var interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(tint ?? Color.black.opacity(0.86), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.35), lineWidth: 1))
        } else if #available(iOS 26.0, *) {
            // The dark tint keeps white labels readable over a white wall or a window.
            content.glassEffect(.regular.tint(tint ?? Color.black.opacity(0.42)).interactive(interactive), in: shape)
        } else {
            content
                .background(tint ?? Color.black.opacity(0.42), in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.20), lineWidth: 0.8))
        }
    }
}

extension View {
    func cameraGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(CameraGlass(shape: shape, tint: tint, interactive: interactive))
    }
}

/// Lets neighbouring glass controls share one sampling pass and melt into each other when they move.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// Round camera control. The whole 48 pt circle takes the touch.
struct CameraRoundButton: View {
    let symbol: String
    let label: String
    var isOn = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(isOn ? Color.yellow : .white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 48, height: 48)
                .contentShape(Circle())
                .cameraGlass(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// One line of news about saving, with at most one thing to do about it.
struct CaptureNoticeBanner: View {
    let notice: CapturePipeline.Notice
    var onRetry: () -> Void
    var onClose: () -> Void

    var body: some View {
        HStack(spacing: BC.Space.sm) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
            Text(verbatim: message)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(BC.Color.labelPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if notice == .photosFailed {
                Button(L("action.retry"), action: onRetry)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(BC.Color.brand)
                    .frame(minHeight: 44)
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(BC.Color.labelSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: L("action.close")))
        }
        .padding(.leading, BC.Space.md)
        .padding(.vertical, 4)
        // Opaque: it carries text that must be read over anything, including the camera picture.
        .background(BC.Color.bgSecondary, in: RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 16, y: 6)
        .accessibilityElement(children: .contain)
    }

    private var message: String {
        switch notice {
        case .recovered(let count): String(format: L("capture.recovered"), locale: activeAppLocale, count)
        case .photosFailed: L("photos.failed")
        case .failed(let text): text
        }
    }

    private var symbol: String {
        switch notice {
        case .recovered: "checkmark.seal.fill"
        case .photosFailed: "photo.badge.exclamationmark"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch notice {
        case .recovered: BC.Color.sealed
        case .photosFailed, .failed: BC.Color.warning
        }
    }
}
