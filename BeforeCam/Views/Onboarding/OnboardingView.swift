import SwiftUI

/// First-launch onboarding: three screens, no typing, under twenty seconds.
/// 1. The problem     (ordinary photos against BeforeCam photos, side by side)
/// 2. Ghost overlay   (a moving preview of lining up the same angle at check-out)
/// 3. How many places (one tap; it pre-selects the matching plan on the paywall and ends onboarding)
/// Camera and location are asked for by the camera screen itself, when the first photo is taken.
/// Gated by @AppStorage("onboarded_v3") in BeforeCamApp; Settings › Developer can replay it.
struct OnboardingView: View {
    var onFinish: () -> Void

    @EnvironmentObject private var languageManager: LanguageManager
    @AppStorage(Plan.suggestedKey) private var suggestedPlanRaw = ""

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    /// Direction of the last move, so Back mirrors the page turn.
    @State private var forward = true
    @State private var visible = false
    @State private var ghostAligned = false
    @State private var finishing = false
    @State private var showingLanguageSheet = false

    private let stepCount = 3

    var body: some View {
        ZStack {
            Color.clear.ignoresSafeArea().brandCanvas()
            StoreBackdrop()
                .opacity(onBlue ? 1 : 0)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, BC.Space.lg)
                    .padding(.top, BC.Space.sm)

                Group {
                    switch step {
                    case 0: problem
                    case 1: ghostPreview
                    default: propertyCount
                    }
                }
                .id(step)
                .transition(.pageTurn(forward: forward))
            }
        }
        .animation(BC.Motion.page, value: step)
        .sheet(isPresented: $showingLanguageSheet) {
            LanguageDropdownSheet()
                .environmentObject(languageManager)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onAppear { reveal() }
        .onChange(of: step) { _, _ in
            visible = false
            reveal()
            // A soft landing once the new screen has settled.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(480))
                Haptics.screenSettled()
            }
        }
    }

    // MARK: - Chrome

    /// Every onboarding screen sits on cream now; the royal blue is kept for buttons and headlines.
    private var onBlue: Bool { false }

    /// Every move between screens goes through here so direction, timing and feel stay the same.
    private func go(to newStep: Int) {
        guard newStep != step, (0..<stepCount).contains(newStep) else { return }
        forward = newStep > step
        // Next run-loop turn, so the leaving screen picks up the new direction before it animates out.
        Task { @MainActor in
            withAnimation(BC.Motion.page) { step = newStep }
        }
    }

    private var topBar: some View {
        HStack(spacing: BC.Space.sm) {
            Button {
                Haptics.selection()
                go(to: step - 1)
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(onBlue ? BC.Color.cream : BC.Color.labelPrimary)
                    .frame(width: 36, height: 36)
                    .background(onBlue ? Color.white.opacity(0.16) : BC.Color.bgSecondary, in: Circle())
            }
            .buttonStyle(.plain)
            .opacity(step > 0 ? 1 : 0)
            .disabled(step == 0)
            .accessibilityLabel(Text(verbatim: L("action.back")))

            HStack(spacing: 6) {
                ForEach(0..<stepCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= step
                              ? (onBlue ? BC.Color.cream : BC.Color.brand)
                              : (onBlue ? Color.white.opacity(0.28) : BC.Color.separator))
                        .frame(height: 4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: String(format: L("onb.stepOf"), locale: activeAppLocale, step + 1, stepCount)))

            Button {
                Haptics.selection()
                showingLanguageSheet = true
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: languageManager.currentLanguage.flag).font(.footnote)
                    Image(systemName: "globe").font(.caption.weight(.semibold))
                }
                .foregroundStyle(onBlue ? .white : BC.Color.labelSecondary)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(onBlue ? Color.white.opacity(0.16) : BC.Color.bgSecondary, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: L("settings.language")))
        }
    }

    // MARK: - 1. The problem, side by side

    private var problem: some View {
        VStack(spacing: BC.Space.md) {
            VStack(spacing: 4) {
                Text(verbatim: "BeforeCam")
                    .font(BC.Typeface.display(22))
                    .foregroundStyle(BC.Color.royal)
                Text(verbatim: L("onb.welcome.tagline"))
                    .font(.caption2.weight(.heavy))
                    .tracking(2.4)
                    .foregroundStyle(BC.Color.labelSecondary)
            }
            .padding(.top, BC.Space.sm)
            .softReveal(visible, delay: 0.05, offsetY: 8)

            StoreHeadline(title: L("onb.problem.title"), subtitle: L("onb.problem.subtitle"), onRoyal: false)
                .softReveal(visible, delay: 0.15, offsetY: 12)

            contrastCard(
                title: L("onb.problem.without"),
                symbol: "xmark.circle.fill",
                tint: BC.Color.danger,
                points: [L("onb.problem.without.1"), L("onb.problem.without.2"), L("onb.problem.without.3")],
                highlighted: false
            )
            .softReveal(visible, delay: 0.30, offsetY: 16)

            contrastCard(
                title: L("onb.problem.with"),
                symbol: "checkmark.seal.fill",
                tint: BC.Color.sealed,
                points: [L("onb.problem.with.1"), L("onb.problem.with.2"), L("onb.problem.with.3")],
                highlighted: true
            )
            .softReveal(visible, delay: 0.50, offsetY: 16)

            Spacer(minLength: 0)

            Button {
                Haptics.stepAdvance()
                go(to: 1)
            } label: {
                Text(verbatim: L("onboarding.continue"))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, BC.Space.lg)
            .softReveal(visible, delay: 0.65, offsetY: 12)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private func contrastCard(title: String, symbol: String, tint: Color, points: [String],
                              highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(tint)
                Text(verbatim: title)
                    .font(BC.Typeface.display(19, weight: .semibold))
                    .foregroundStyle(BC.Color.labelPrimary)
            }
            ForEach(points, id: \.self) { point in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: highlighted ? "checkmark" : "minus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 16)
                    Text(verbatim: point)
                        .font(.subheadline)
                        .foregroundStyle(highlighted ? BC.Color.labelPrimary : BC.Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(highlighted ? BC.Color.oat.opacity(0.55) : BC.Color.bgSecondary,
                    in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                .stroke(highlighted ? BC.Color.royal.opacity(0.55) : BC.Color.oat, lineWidth: 1.5)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - 2. Ghost overlay preview

    private var ghostPreview: some View {
        VStack(spacing: BC.Space.md) {
            StoreHeadline(title: L("onb.ghost.title"), subtitle: L("onb.ghost.subtitle"), onRoyal: false)
                .padding(.top, BC.Space.lg)
                .softReveal(visible, delay: 0.05, offsetY: 12)

            ghostDemo
                .softReveal(visible, delay: 0.20, offsetY: 18, scale: 0.97)

            Spacer(minLength: 0)

            Button {
                Haptics.stepAdvance()
                go(to: 2)
            } label: {
                Text(verbatim: L("onboarding.continue"))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, BC.Space.lg)
            .softReveal(visible, delay: 0.35, offsetY: 12)
        }
        .padding(.horizontal, BC.Space.xl)
        .task { await playGhostDemo() }
    }

    /// A small stand-in for the camera: the live picture, with the Before photo floating over it
    /// at 30% and sliding into place, the way the real viewfinder overlay works.
    private var ghostDemo: some View {
        VStack(spacing: BC.Space.sm) {
            ZStack {
                Image("IllustrationCapture")
                    .resizable()
                    .scaledToFill()
                Image("IllustrationCapture")
                    .resizable()
                    .scaledToFill()
                    .opacity(0.30)
                    .offset(x: ghostAligned ? 0 : 22, y: ghostAligned ? 0 : -14)
                    .rotationEffect(.degrees(ghostAligned ? 0 : 2.5))
                VStack {
                    HStack {
                        StatusPill(verbatim: L(Phase.checkIn.labelKey), systemImage: "square.on.square.dashed", tone: .brand)
                        Spacer()
                        if ghostAligned {
                            StatusPill(verbatim: L("onb.ghost.aligned"), systemImage: "checkmark", tone: .sealed)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    Spacer()
                }
                .padding(10)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 260)
            .clipShape(RoundedRectangle(cornerRadius: BC.Radius.xl, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.xl, style: .continuous)
                    .stroke(BC.Color.oat, lineWidth: 1.5)
            )

            // A picture of the real control: overlay strength, 30% by default.
            HStack(spacing: 10) {
                Image(systemName: "square.on.square.dashed")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BC.Color.royal)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(BC.Color.separator)
                        Capsule().fill(BC.Color.brand).frame(width: proxy.size.width * 0.33)
                        Circle()
                            .fill(.white)
                            .frame(width: 18, height: 18)
                            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                            .offset(x: proxy.size.width * 0.33 - 9)
                    }
                }
                .frame(height: 18)
                Text(verbatim: 0.30.formatted(.percent.precision(.fractionLength(0)).locale(activeAppLocale)))
                    .font(.footnote.monospacedDigit().weight(.semibold))
                    .foregroundStyle(BC.Color.labelSecondary)
            }
            .padding(.horizontal, 4)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: L("onb.ghost.subtitle")))
    }

    private func playGhostDemo() async {
        if reduceMotion {
            ghostAligned = true
            return
        }
        ghostAligned = false
        try? await Task.sleep(for: .milliseconds(900))
        if Task.isCancelled { return }
        withAnimation(.spring(response: 0.9, dampingFraction: 0.78)) { ghostAligned = true }
        Haptics.selection()
    }

    // MARK: - 3. One tap: how many places

    private var propertyCount: some View {
        VStack(spacing: BC.Space.lg) {
            StoreHeadline(title: L("onb.count.title"), subtitle: L("onb.count.subtitle"), onRoyal: false)
                .padding(.top, BC.Space.xl)
                .softReveal(visible, delay: 0.05, offsetY: 12)

            VStack(spacing: BC.Space.sm) {
                ForEach(Array(Plan.allCases.enumerated()), id: \.element.id) { index, plan in
                    countCard(plan)
                        .softReveal(visible, delay: 0.12 + Double(index) * 0.06, offsetY: 14)
                }
            }

            Spacer(minLength: 0)

            Text(verbatim: L("onb.count.footnote"))
                .font(.footnote)
                .foregroundStyle(BC.Color.labelSecondary)
                .multilineTextAlignment(.center)
                .padding(.bottom, BC.Space.lg)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private func countLabel(_ plan: Plan) -> String {
        switch plan {
        case .single: L("onb.count.1")
        case .duo: L("onb.count.2")
        case .trio: L("onb.count.3")
        case .portfolio: L("onb.count.4")
        }
    }

    private func countArt(_ plan: Plan) -> String {
        switch plan {
        case .single: "PlanSingle"
        case .duo: "PlanDuo"
        case .trio: "PlanTrio"
        case .portfolio: "PlanPortfolio"
        }
    }

    private func countCard(_ plan: Plan) -> some View {
        let isSelected = suggestedPlanRaw == plan.rawValue
        return Button {
            guard !finishing else { return }
            finishing = true
            Haptics.selection()
            // The answer only pre-selects the matching plan later; it limits nothing.
            suggestedPlanRaw = plan.rawValue
            // One tap is the whole step: show the tick, then go.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(380))
                Haptics.stepAdvance()
                onFinish()
            }
        } label: {
            HStack(spacing: BC.Space.sm) {
                PaintedTile(imageName: countArt(plan), size: 64, anchorTop: true)
                Text(verbatim: countLabel(plan))
                    .font(BC.Typeface.display(21, weight: .semibold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "chevron.forward")
                    .font(isSelected ? .title3 : .subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? BC.Color.brand : BC.Color.labelTertiary)
            }
            .padding(10)
            .padding(.trailing, 6)
            .background(BC.Color.bgSecondary, in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                    .stroke(isSelected ? BC.Color.brand : BC.Color.oat, lineWidth: isSelected ? 2 : 1.5)
            )
            .scaleEffect(isSelected ? 1.02 : 1)
            .animation(BC.Motion.snappySpring, value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func reveal() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(40))
            visible = true
        }
    }
}
