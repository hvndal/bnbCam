import SwiftUI

/// A slow, hand-holding guide at the top of the Stays screen. It shows one thing to do at a time:
/// add your place, take the check-in photos, send the proof report. Finished steps tick off,
/// the current step opens up with one sentence and one button, and the rest wait their turn.
struct GettingStartedGuide: View {
    let hasPlace: Bool
    let hasPhotos: Bool
    let reportOpened: Bool
    var onAddPlace: () -> Void
    var onTakePhotos: () -> Void
    var onSendReport: () -> Void
    var onHide: () -> Void

    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: Int {
        if !hasPlace { return 1 }
        if !hasPhotos { return 2 }
        if !reportOpened { return 3 }
        return 4
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BC.Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: L("guide.title"))
                        .font(BC.Typeface.display(22))
                        .foregroundStyle(BC.Color.brand)
                    Text(verbatim: current > 3 ? L("guide.done") : String(format: L("guide.progress"), locale: activeAppLocale, min(current, 3), 3))
                        .font(.footnote)
                        .foregroundStyle(BC.Color.labelSecondary)
                }
                Spacer()
                Button {
                    Haptics.selection()
                    onHide()
                } label: {
                    Text(verbatim: L("guide.hide"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(BC.Color.labelSecondary)
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                row(1, title: L("guide.step1.title"), detail: L("guide.step1.body"), action: L("guide.step1.action"), run: onAddPlace)
                divider
                row(2, title: L("guide.step2.title"), detail: L("guide.step2.body"), action: L("guide.step2.action"), run: onTakePhotos)
                divider
                row(3, title: L("guide.step3.title"), detail: L("guide.step3.body"), action: L("guide.step3.action"), run: onSendReport)
            }

            if hasPlace {
                Text(verbatim: L("guide.removeHint"))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(BC.Space.md)
        .background(BC.Color.bgSecondary, in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                .stroke(BC.Color.oat, lineWidth: 1.5)
        )
        .animation(BC.Motion.gentleSpring, value: current)
        .task { await reveal() }
    }

    private var divider: some View {
        Rectangle()
            .fill(BC.Color.oatShadow.opacity(0.5))
            .frame(height: 0.5)
            .padding(.leading, 42)
    }

    /// Rows arrive one after another, each with a light tick, so the list reads top to bottom.
    private func reveal() async {
        guard shown < 3 else { return }
        if reduceMotion {
            shown = 3
            return
        }
        for stage in 1...3 {
            try? await Task.sleep(for: .milliseconds(stage == 1 ? 350 : 550))
            if Task.isCancelled { return }
            withAnimation(BC.Motion.slowReveal) { shown = stage }
            Haptics.selection()
        }
    }

    private func row(_ number: Int, title: String, detail: String, action: String, run: @escaping () -> Void) -> some View {
        let done = number < current
        let active = number == current
        return HStack(alignment: .top, spacing: BC.Space.sm) {
            ZStack {
                Circle()
                    .fill(done ? BC.Color.sealed : (active ? BC.Color.rust : BC.Color.oat))
                    .frame(width: 30, height: 30)
                if done {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white)
                } else {
                    Text(verbatim: "\(number)")
                        .font(BC.Typeface.display(15))
                        .foregroundStyle(active ? BC.Color.cream : BC.Color.labelSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(active || done ? BC.Color.labelPrimary : BC.Color.labelSecondary)
                    .strikethrough(done, color: BC.Color.labelSecondary)
                if active {
                    Text(verbatim: detail)
                        .font(.footnote)
                        .foregroundStyle(BC.Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        Haptics.stepAdvance()
                        run()
                    } label: {
                        Text(verbatim: action)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(BC.Color.royal, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .opacity(shown >= number ? 1 : 0)
        .offset(y: shown >= number ? 0 : 10)
        .accessibilityElement(children: .combine)
    }
}

/// A wide, obvious way to add another place, at the end of the list. The small plus in the corner stays too.
struct AddPlaceCard: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: BC.Space.sm) {
                Image(systemName: "plus")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(BC.Color.brand)
                    .frame(width: 40, height: 40)
                    .background(BC.Color.oat, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: L("stays.add.title"))
                        .font(.headline)
                        .foregroundStyle(BC.Color.labelPrimary)
                    Text(verbatim: L("stays.add.body"))
                        .font(.footnote)
                        .foregroundStyle(BC.Color.labelSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(BC.Space.md)
            .frame(maxWidth: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                    .strokeBorder(BC.Color.oatShadow, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            )
        }
        .buttonStyle(.plain)
    }
}
