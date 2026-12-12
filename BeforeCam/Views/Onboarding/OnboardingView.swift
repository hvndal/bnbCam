import AVFoundation
import CoreLocation
import SwiftUI

/// First-launch onboarding, three screens in the royal blue and oat brand look.
/// Each Continue turns the page with BC.Motion.page and a soft haptic; nothing snaps.
/// The three screens:
/// 1. Welcome / value  (royal backdrop + the painted portrait)
/// 2. How it works     (three steps: take photos, each is sealed, send one report)
/// 3. Quick setup      (one tap: 1–2 properties, multi-property manager, guest / tenant)
/// 4. Permission priming (plain-English why, then the iOS prompts; mirrors screenshot 5)
/// Gated by @AppStorage("onboarded_v3") in BeforeCamApp; Settings › Developer can replay it.
struct OnboardingView: View {
    var onFinish: () -> Void

    @EnvironmentObject private var languageManager: LanguageManager
    @StateObject private var location = LocationProvider()
    @AppStorage(UserRole.storageKey) private var roleRaw = ""

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    /// Direction of the last move, so Back mirrors the page turn.
    @State private var forward = true
    @State private var visible = false
    /// How many of the three "How it works" steps have been revealed so far.
    @State private var howStage = 0
    @State private var showingLanguageSheet = false
    @State private var cameraGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var locationGranted = false
    @State private var requesting = false

    private let stepCount = 5
    private var role: UserRole? { UserRole(rawValue: roleRaw) }

    var body: some View {
        ZStack {
            // Welcome sits on royal blue like the icon; the pickers and permissions are on cream.
            BC.Color.bgPrimary.ignoresSafeArea()
            StoreBackdrop()
                .opacity(onBlue ? 1 : 0)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, BC.Space.lg)
                    .padding(.top, BC.Space.sm)

                Group {
                    switch step {
                    case 0: welcome
                    case 1: howItWorks
                    case 2: whyItMatters
                    case 3: quickSetup
                    default: permissions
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
        .onAppear {
            refreshPermissions()
            reveal()
        }
        .onChange(of: step) { _, _ in
            visible = false
            reveal()
            // A soft landing once the new screen has settled.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(480))
                Haptics.screenSettled()
            }
        }
        .onChange(of: location.authorization) { _, status in
            let granted = status == .authorizedWhenInUse || status == .authorizedAlways
            if granted && !locationGranted { Haptics.success() }
            locationGranted = granted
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

    // MARK: - 1. Welcome / value

    private var welcome: some View {
        VStack(spacing: BC.Space.md) {
            // Quiet signature, like a label: the name and what it is for, nothing else.
            VStack(spacing: 4) {
                Text(verbatim: "BeforeCam")
                    .font(BC.Typeface.display(22))
                    .foregroundStyle(BC.Color.royal)
                Text(verbatim: L("onb.welcome.tagline"))
                    .font(.caption2.weight(.heavy))
                    .tracking(2.4)
                    .foregroundStyle(BC.Color.rust)
            }
            .padding(.top, BC.Space.sm)
            .softReveal(visible, delay: 0.10, offsetY: 8)

            heroCard
                .softReveal(visible, delay: 0.35, offsetY: 22, scale: 0.97)

            StoreHeadline(title: L("onb.welcome.title"), subtitle: L("onb.welcome.subtitle"), onRoyal: false)
                .softReveal(visible, delay: 0.70, offsetY: 12)

            VStack(alignment: .leading, spacing: 0) {
                outcomeRow("checkmark.shield.fill", L("onb.welcome.point1"))
                    .softReveal(visible, delay: 1.00, offsetY: 10)
                hairline
                outcomeRow("wand.and.stars.inverse", L("onb.welcome.point2"))
                    .softReveal(visible, delay: 1.18, offsetY: 10)
                hairline
                outcomeRow("doc.richtext.fill", L("onb.welcome.point3"))
                    .softReveal(visible, delay: 1.36, offsetY: 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)

            Button {
                Haptics.stepAdvance()
                go(to: 1)
            } label: {
                Text(verbatim: L("onboarding.start"))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, BC.Space.lg)
            .softReveal(visible, delay: 1.60, offsetY: 12)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private var hairline: some View {
        Rectangle()
            .fill(BC.Color.oatShadow.opacity(0.55))
            .frame(height: 0.5)
            .padding(.leading, 40)
    }

    /// The mascot, cut out of her blue background so she sits directly on the cream page
    /// and fades into it at the bottom. No box, no border, no shadow.
    private var heroCard: some View {
        Image("WelcomeLady")
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity)
            .frame(maxHeight: 250)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: L("onb.welcome.heroA11y")))
    }

    private func outcomeRow(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BC.Color.royal)
                .frame(width: 28)
            Text(verbatim: text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(BC.Color.labelPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
    }

    // MARK: - 2. How it works

    private var howItWorks: some View {
        VStack(spacing: BC.Space.md) {
            StoreHeadline(title: L("onb.how.title"), subtitle: L("onb.how.subtitle"), onRoyal: false)
                .padding(.top, BC.Space.lg)
                .softReveal(visible, delay: 0.05, offsetY: 12)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    howStep(1, symbol: "camera.viewfinder", art: "HowCapture",
                            title: L("onb.how.step1.title"), detail: L("onb.how.step1.body"), isLast: false)
                    howStep(2, symbol: "checkmark.shield.fill", art: "HowSeal",
                            title: L("onb.how.step2.title"), detail: L("onb.how.step2.body"), isLast: false) {
                        stampFacts
                    }
                    howStep(3, symbol: "doc.richtext.fill", art: "HowReport",
                            title: L("onb.how.step3.title"), detail: L("onb.how.step3.body"), isLast: true)
                }
                .padding(.top, 2)
            }

            Button {
                Haptics.stepAdvance()
                go(to: 2)
            } label: {
                Text(verbatim: L("onboarding.continue"))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, BC.Space.lg)
            .softReveal(visible, delay: 0.30, offsetY: 12)
        }
        .padding(.horizontal, BC.Space.xl)
        .task { await playHowReveal() }
    }

    /// Steps arrive one at a time (1, then 2, then 3), each with a light tick, like a list being checked off.
    /// Continue stays available throughout, so nobody has to wait. Reduce Motion shows everything at once.
    private func playHowReveal() async {
        guard howStage < 3 else { return }
        if reduceMotion {
            howStage = 3
            return
        }
        for stage in 1...3 {
            try? await Task.sleep(for: .milliseconds(stage == 1 ? 450 : 950))
            if Task.isCancelled { return }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { howStage = stage }
            Haptics.selection()
        }
    }

    /// What gets stamped on a photo, in everyday words.
    private var stampFacts: some View {
        VStack(alignment: .leading, spacing: 8) {
            stampFact("clock.fill", L("onb.how.stamp.when"))
            stampFact("mappin.and.ellipse", L("onb.how.stamp.where"))
            stampFact("iphone", L("onb.how.stamp.device"))
            stampFact("lock.fill", L("onb.how.stamp.seal"))
        }
        .padding(.top, 6)
    }

    private func stampFact(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(BC.Color.rust)
                .frame(width: 18)
            Text(verbatim: text)
                .font(.footnote)
                .foregroundStyle(BC.Color.labelPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func howStep(_ number: Int, symbol: String, art: String, title: String, detail: String,
                         isLast: Bool) -> some View {
        howStep(number, symbol: symbol, art: art, title: title, detail: detail, isLast: isLast) { EmptyView() }
    }

    /// One numbered step: a rust number on a rail that draws down to the next step, and a card beside it.
    /// The card shows the step's picture when the asset exists, and falls back to an icon when it does not.
    private func howStep<Extra: View>(_ number: Int, symbol: String, art: String, title: String, detail: String,
                                      isLast: Bool, @ViewBuilder extra: () -> Extra) -> some View {
        let shown = howStage >= number
        let railDrawn = howStage > number
        return HStack(alignment: .top, spacing: BC.Space.sm) {
            VStack(spacing: 0) {
                Text(verbatim: "\(number)")
                    .font(BC.Typeface.display(17))
                    .foregroundStyle(BC.Color.cream)
                    .frame(width: 34, height: 34)
                    .background(BC.Color.rust, in: Circle())
                    .scaleEffect(shown ? 1 : 0.6)
                Rectangle()
                    .fill(isLast ? Color.clear : BC.Color.oatShadow.opacity(0.7))
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
                    .scaleEffect(x: 1, y: railDrawn ? 1 : 0, anchor: .top)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: BC.Space.sm) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: title)
                            .font(BC.Typeface.display(19, weight: .semibold))
                            .foregroundStyle(BC.Color.labelPrimary)
                        Text(verbatim: detail)
                            .font(.subheadline)
                            .foregroundStyle(BC.Color.labelSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if UIImage(named: art) != nil {
                        PaintedTile(imageName: art, size: 76)
                    } else {
                        IconTile(symbol: symbol, size: 44)
                    }
                }
                extra()
            }
            .padding(14)
            .background(BC.Color.bgSecondary, in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                    .stroke(BC.Color.oat, lineWidth: 1.5)
            )
            .padding(.bottom, isLast ? 0 : BC.Space.sm)
        }
        .fixedSize(horizontal: false, vertical: true)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 3. Why the proof stamp matters

    /// Plain-words answers to the three questions people actually have:
    /// what is metadata, why can't it be faked, and how does it save me money.
    private var whyItMatters: some View {
        VStack(spacing: BC.Space.md) {
            StoreHeadline(title: L("onb.why.title"), subtitle: L("onb.why.subtitle"), onRoyal: false)
                .padding(.top, BC.Space.lg)
                .softReveal(visible, delay: 0.05, offsetY: 12)

            ScrollView(showsIndicators: false) {
                VStack(spacing: BC.Space.sm) {
                    whyCard(symbol: "info.circle.fill", title: L("onb.why.what.title"), detail: L("onb.why.what.body"))
                        .softReveal(visible, delay: 0.14, offsetY: 16)
                    whyCard(symbol: "lock.shield.fill", title: L("onb.why.fake.title"), detail: L("onb.why.fake.body"))
                        .softReveal(visible, delay: 0.26, offsetY: 16)
                    whyCard(symbol: "banknote.fill", title: L("onb.why.money.title"), detail: L("onb.why.money.body"),
                            highlighted: true)
                        .softReveal(visible, delay: 0.38, offsetY: 16)
                }
                .padding(.top, 2)
            }

            Button {
                Haptics.stepAdvance()
                go(to: 3)
            } label: {
                Text(verbatim: L("onboarding.continue"))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, BC.Space.lg)
            .softReveal(visible, delay: 0.50, offsetY: 12)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private func whyCard(symbol: String, title: String, detail: String, highlighted: Bool = false) -> some View {
        HStack(alignment: .top, spacing: BC.Space.sm) {
            IconTile(symbol: symbol, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(BC.Typeface.display(19, weight: .semibold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Text(verbatim: detail)
                    .font(.subheadline)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(highlighted ? BC.Color.oat.opacity(0.55) : BC.Color.bgSecondary,
                    in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                .stroke(highlighted ? BC.Color.rust.opacity(0.55) : BC.Color.oat, lineWidth: 1.5)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - 4. Quick setup (one tap)

    private var quickSetup: some View {
        VStack(spacing: BC.Space.lg) {
            StoreHeadline(title: L("onb.setup.title"), subtitle: L("onb.setup.subtitle"), onRoyal: false)
                .padding(.top, BC.Space.xl)
                .softReveal(visible, delay: 0.05, offsetY: 12)

            VStack(spacing: BC.Space.sm) {
                ForEach(Array(UserRole.allCases.enumerated()), id: \.element.id) { index, option in
                    roleCard(option)
                        .softReveal(visible, delay: 0.12 + Double(index) * 0.06, offsetY: 14)
                }
            }

            Spacer(minLength: 0)

            Text(verbatim: L("onb.setup.footnote"))
                .font(.footnote)
                .foregroundStyle(BC.Color.labelSecondary)
                .multilineTextAlignment(.center)
                .padding(.bottom, BC.Space.lg)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private func roleCard(_ option: UserRole) -> some View {
        let isSelected = role == option
        return Button {
            Haptics.selection()
            roleRaw = option.rawValue
            // One tap is the whole step: show the tick, then move on.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(380))
                Haptics.stepAdvance()
                go(to: 4)
            }
        } label: {
            HStack(spacing: BC.Space.sm) {
                PaintedTile(imageName: option.artName, size: 84, anchorTop: true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: option.title)
                        .font(BC.Typeface.display(19, weight: .semibold))
                        .foregroundStyle(BC.Color.labelPrimary)
                    Text(verbatim: option.detail)
                        .font(.footnote)
                        .foregroundStyle(BC.Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? BC.Color.brand : BC.Color.labelTertiary)
            }
            .padding(10)
            .padding(.trailing, 4)
            .background(BC.Color.bgSecondary, in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                    .stroke(isSelected ? BC.Color.brand : BC.Color.oat, lineWidth: isSelected ? 2 : 1.5)
            )
            .shadow(color: isSelected ? BC.Color.royal.opacity(0.18) : .clear, radius: 12, y: 5)
            .scaleEffect(isSelected ? 1.02 : 1)
            .animation(BC.Motion.snappySpring, value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 4. Permission priming (mirrors App Store screenshot 5)

    private var permissions: some View {
        VStack(spacing: BC.Space.lg) {
            Spacer(minLength: BC.Space.sm)

            Image(systemName: "lock.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(BC.Color.brandGradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: BC.Color.brand.opacity(0.3), radius: 12, y: 6)
                .softReveal(visible, delay: 0.04, offsetY: 10, scale: 0.9)

            VStack(spacing: BC.Space.xs) {
                Text(verbatim: L("onb.perm.title"))
                    .font(BC.Typeface.display(29))
                    .tracking(-0.3)
                    .foregroundStyle(BC.Color.labelPrimary)
                Text(verbatim: L("onb.perm.body"))
                    .font(.callout)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .softReveal(visible, delay: 0.10, offsetY: 12)

            VStack(spacing: BC.Space.sm) {
                permissionRow(
                    symbol: "camera",
                    title: L("permission.camera.title"),
                    tag: L("permission.required"),
                    detail: L("onb.perm.camera"),
                    granted: cameraGranted
                )
                permissionRow(
                    symbol: "location",
                    title: L("meta.location"),
                    tag: L("permission.recommended"),
                    detail: L("onb.perm.location"),
                    granted: locationGranted
                )
            }
            .softReveal(visible, delay: 0.18, offsetY: 14)

            Text(verbatim: L("onb.perm.private"))
                .font(.footnote)
                .foregroundStyle(BC.Color.labelTertiary)
                .multilineTextAlignment(.center)
                .softReveal(visible, delay: 0.24, offsetY: 10)

            Spacer(minLength: 0)

            VStack(spacing: BC.Space.xs) {
                Button(action: allowAndContinue) {
                    HStack(spacing: 8) {
                        if requesting { ProgressView().tint(.white) }
                        Text(verbatim: (cameraGranted && locationGranted) ? L("onboarding.continue") : L("onb.perm.allow"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(requesting)

                Button {
                    Haptics.selection()
                    onFinish()
                } label: {
                    Text(verbatim: L("onb.perm.later"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BC.Color.labelSecondary)
                        .padding(.vertical, 6)
                }
            }
            .padding(.bottom, BC.Space.md)
            .softReveal(visible, delay: 0.30, offsetY: 12)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private func permissionRow(symbol: String, title: String, tag: String, detail: String, granted: Bool) -> some View {
        HStack(alignment: .top, spacing: BC.Space.sm) {
            IconTile(symbol: granted ? "checkmark" : symbol)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: title)
                        .font(.headline)
                        .foregroundStyle(BC.Color.labelPrimary)
                    StatusPill(verbatim: granted ? L("onb.perm.allowed") : tag, tone: granted ? .sealed : .brand)
                }
                Text(verbatim: detail)
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .surfaceCard()
        .animation(BC.Motion.gentleSpring, value: granted)
    }

    // MARK: - Actions

    /// Explains first, then asks: camera prompt, then location prompt, then straight on to the first photo.
    private func allowAndContinue() {
        Haptics.tap()
        if cameraGranted && locationGranted {
            onFinish()
            return
        }
        requesting = true
        Task { @MainActor in
            defer { requesting = false }
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                cameraGranted = await AVCaptureDevice.requestAccess(for: .video)
                if cameraGranted { Haptics.success() }
            }
            if location.authorization == .notDetermined {
                location.requestPermission()
                // Wait (briefly) for the answer so the tick shows before moving on.
                for _ in 0..<40 where location.authorization == .notDetermined {
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            refreshPermissions()
            try? await Task.sleep(for: .milliseconds(350))
            onFinish()
        }
    }

    private func reveal() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(40))
            visible = true
        }
    }

    private func refreshPermissions() {
        cameraGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        let status = location.authorization
        locationGranted = status == .authorizedWhenInUse || status == .authorizedAlways
    }
}
