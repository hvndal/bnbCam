import AVFoundation
import CoreLocation
import SwiftUI

/// Slow, unhurried, Apple-crafted onboarding flow with frosted 3D glass illustrations,
/// interactive live sealing visualizations, real permission feedback, and tactile haptics.
struct OnboardingView: View {
    var onFinish: () -> Void

    @EnvironmentObject private var languageManager: LanguageManager
    @StateObject private var location = LocationProvider()

    @State private var step = 0
    @State private var stageVisible = false
    @State private var showingLanguageSheet = false
    @State private var cameraGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var locationGranted = false
    @State private var activeChainNode = 0

    private let totalSteps = 6 // 0..4 story steps + 5 paywall

    var body: some View {
        ZStack {
            AmbientCanvas(
                accent: step == 2 ? BC.Color.sealed : BC.Color.brand,
                secondaryAccent: step == 2 ? BC.Color.brand : BC.Color.sealed
            )
            .animation(.easeInOut(duration: 0.7), value: step)

            VStack(spacing: 0) {
                topNavigationBar
                    .padding(.horizontal, BC.Space.lg)
                    .padding(.top, BC.Space.sm)
                    .padding(.bottom, BC.Space.xs)

                Group {
                    switch step {
                    case 0: welcomeStage
                    case 1: cameraStage
                    case 2: hashChainStage
                    case 3: reportStage
                    case 4: privacyStage
                    default: PaywallView(onDone: onFinish)
                    }
                }
                .id(step)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(x: 24)),
                    removal: .opacity.combined(with: .offset(x: -24))
                ))
            }
        }
        .sheet(isPresented: $showingLanguageSheet) {
            NavigationStack {
                LanguagePickerView(presentation: .settings)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(L("action.close")) { showingLanguageSheet = false }
                        }
                    }
            }
            .environmentObject(languageManager)
        }
        .onAppear {
            refreshPermissions()
            triggerStageReveal()
        }
        .onChange(of: step) { _, newStep in
            stageVisible = false
            triggerStageReveal()
            if newStep == 2 {
                startChainAnimation()
            }
        }
        .onChange(of: location.authorization) { _, status in
            let granted = status == .authorizedWhenInUse || status == .authorizedAlways
            if granted && !locationGranted { Haptics.success() }
            locationGranted = granted
        }
    }

    // MARK: - Top Navigation Chrome

    private var topNavigationBar: some View {
        HStack(spacing: BC.Space.sm) {
            if step > 0 {
                Button {
                    Haptics.selection()
                    withAnimation(BC.Motion.gentleSpring) { step -= 1 }
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BC.Color.labelPrimary)
                        .frame(width: 36, height: 36)
                        .surfaceCard(radius: 18)
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(width: 36, height: 36)
            }

            // Segmented capsule progress bar
            HStack(spacing: 6) {
                ForEach(0..<totalSteps, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? BC.Color.brand : BC.Color.separator.opacity(0.6))
                        .frame(height: 4)
                        .animation(BC.Motion.gentleSpring, value: step)
                }
            }

            Button {
                Haptics.selection()
                showingLanguageSheet = true
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: languageManager.currentLanguage.flag)
                        .font(.footnote)
                    Image(systemName: "globe")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BC.Color.labelSecondary)
                }
                .padding(.horizontal, 10)
                .frame(height: 36)
                .surfaceCard(radius: 18)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: L("settings.language")))
        }
    }

    // MARK: - Stage 0: Welcome

    private var welcomeStage: some View {
        VStack(spacing: BC.Space.lg) {
            Spacer(minLength: 8)

            IllustrationStage(imageName: "IllustrationCapture", size: 240)
                .softReveal(stageVisible, delay: 0.05, offsetY: 22, scale: 0.93)

            VStack(spacing: BC.Space.sm) {
                StatusPill(verbatim: L("seal.sealedOnDevice"), systemImage: "checkmark.shield.fill", tone: .sealed)
                    .softReveal(stageVisible, delay: 0.22, offsetY: 14)

                Text(verbatim: L("onboarding.welcome.title"))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(BC.Color.labelPrimary)
                    .softReveal(stageVisible, delay: 0.34, offsetY: 16)

                Text(verbatim: L("onboarding.welcome.body"))
                    .font(.body)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .softReveal(stageVisible, delay: 0.48, offsetY: 16)

                Text(verbatim: L("onboarding.welcome.audience"))
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
                    .softReveal(stageVisible, delay: 0.60, offsetY: 12)
            }

            Spacer(minLength: 8)

            Button {
                advanceStep()
            } label: {
                HStack(spacing: 8) {
                    Text(verbatim: L("onboarding.start"))
                    Image(systemName: "arrow.forward")
                        .font(.subheadline.weight(.bold))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, BC.Space.lg)
            .softReveal(stageVisible, delay: 0.72, offsetY: 18)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    // MARK: - Stage 1: Guided Room Camera & Live Telemetry

    private var cameraStage: some View {
        VStack(spacing: BC.Space.md) {
            Spacer(minLength: 4)

            IllustrationStage(imageName: "IllustrationCameraLens", size: 210)
                .softReveal(stageVisible, delay: 0.05, offsetY: 22, scale: 0.93)

            // Mini live cryptographic HUD preview showing BeforeCam's camera precision
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: BC.Space.sm) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: Formatters.hudStamp(context.date, timeZoneID: TimeZone.current.identifier))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                        Text(verbatim: "GPS · ALT · HDG · SHA-256")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        Circle()
                            .fill(BC.Color.sealed)
                            .frame(width: 7, height: 7)
                        Text(verbatim: L("seal.sealed"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(BC.Color.sealed.opacity(0.32), in: Capsule())
                    .overlay(Capsule().stroke(BC.Color.sealed.opacity(0.75), lineWidth: 1))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.07, green: 0.09, blue: 0.13))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(.white.opacity(0.14), lineWidth: 1)
                )
            }
            .softReveal(stageVisible, delay: 0.24, offsetY: 16)

            VStack(spacing: BC.Space.xs) {
                Text(verbatim: L("sealing.step1.title"))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .softReveal(stageVisible, delay: 0.36, offsetY: 16)

                Text(verbatim: L("sealing.step1.body"))
                    .font(.body)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .softReveal(stageVisible, delay: 0.48, offsetY: 16)
            }

            Spacer(minLength: 4)

            continueButton(delay: 0.64)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    // MARK: - Stage 2: Cryptographic Hash Chain

    private var hashChainStage: some View {
        VStack(spacing: BC.Space.md) {
            Spacer(minLength: 4)

            IllustrationStage(imageName: "IllustrationSealChain", size: 210)
                .softReveal(stageVisible, delay: 0.05, offsetY: 22, scale: 0.93)

            // Interactive choreographed 3-link SHA-256 chain strip
            HStack(spacing: 6) {
                chainNode(index: 1, label: L("room.entrance"), hash: "9f3a…c21e", lit: activeChainNode >= 1)
                chainConnector(lit: activeChainNode >= 2)
                chainNode(index: 2, label: L("room.living"), hash: "4b8d…7a09", lit: activeChainNode >= 2)
                chainConnector(lit: activeChainNode >= 3)
                chainNode(index: 3, label: L("room.kitchen"), hash: "e1c4…53f1", lit: activeChainNode >= 3)
            }
            .softReveal(stageVisible, delay: 0.24, offsetY: 16)

            VStack(spacing: BC.Space.xs) {
                Text(verbatim: L("sealing.step2.title"))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .softReveal(stageVisible, delay: 0.36, offsetY: 16)

                Text(verbatim: L("sealing.step2.body"))
                    .font(.body)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .softReveal(stageVisible, delay: 0.48, offsetY: 16)
            }

            Spacer(minLength: 4)

            continueButton(delay: 0.64)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private func chainNode(index: Int, label: String, hash: String, lit: Bool) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: lit ? "checkmark.seal.fill" : "seal")
                    .font(.caption)
                    .foregroundStyle(lit ? BC.Color.sealed : BC.Color.labelTertiary)
                Text(verbatim: "#\(index)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(lit ? BC.Color.labelPrimary : BC.Color.labelTertiary)
            }
            Text(verbatim: label)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(BC.Color.labelSecondary)
            Text(verbatim: hash)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(lit ? BC.Color.sealed : BC.Color.labelTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .surfaceCard(radius: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(lit ? BC.Color.sealed.opacity(0.65) : Color.clear, lineWidth: 1.4)
        )
        .scaleEffect(lit ? 1.0 : 0.95)
        .animation(BC.Motion.gentleSpring, value: lit)
    }

    private func chainConnector(lit: Bool) -> some View {
        Image(systemName: "link")
            .font(.caption2.weight(.bold))
            .foregroundStyle(lit ? BC.Color.sealed : BC.Color.labelTertiary.opacity(0.4))
            .scaleEffect(lit ? 1.08 : 0.85)
            .animation(BC.Motion.gentleSpring, value: lit)
    }

    // MARK: - Stage 3: Instant PDF + ZIP Proof Reports

    private var reportStage: some View {
        VStack(spacing: BC.Space.md) {
            Spacer(minLength: 4)

            IllustrationStage(imageName: "IllustrationReport", size: 220)
                .softReveal(stageVisible, delay: 0.05, offsetY: 22, scale: 0.93)

            // Share bundle capability strip
            HStack(spacing: BC.Space.xs) {
                reportBadge(icon: "doc.richtext.fill", text: "PDF", tint: BC.Color.brand)
                reportBadge(icon: "doc.zipper", text: "ZIP", tint: BC.Color.brand)
                reportBadge(icon: "checkmark.seal.fill", text: "SHA-256", tint: BC.Color.sealed)
            }
            .softReveal(stageVisible, delay: 0.24, offsetY: 14)

            VStack(spacing: BC.Space.xs) {
                Text(verbatim: L("sealing.step3.title"))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .softReveal(stageVisible, delay: 0.36, offsetY: 16)

                Text(verbatim: L("sealing.step3.body"))
                    .font(.body)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .softReveal(stageVisible, delay: 0.48, offsetY: 16)
            }

            Spacer(minLength: 4)

            continueButton(delay: 0.64)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private func reportBadge(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(verbatim: text)
                .font(.caption.weight(.bold))
                .foregroundStyle(BC.Color.labelPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .surfaceCard(radius: 14)
    }

    // MARK: - Stage 4: Private by Design & Interactive Permissions

    private var privacyStage: some View {
        VStack(spacing: BC.Space.md) {
            Spacer(minLength: 4)

            IllustrationStage(imageName: "IllustrationVault", size: 175)
                .softReveal(stageVisible, delay: 0.04, offsetY: 20, scale: 0.93)

            VStack(spacing: 6) {
                Text(verbatim: L("onboarding.private.title"))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .softReveal(stageVisible, delay: 0.20, offsetY: 14)

                Text(verbatim: L("onboarding.private.body"))
                    .font(.subheadline)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .softReveal(stageVisible, delay: 0.30, offsetY: 14)
            }

            VStack(spacing: BC.Space.xs) {
                Button {
                    Task {
                        let ok = await AVCaptureDevice.requestAccess(for: .video)
                        cameraGranted = ok
                        if ok { Haptics.success() } else { Haptics.selection() }
                    }
                } label: {
                    PermissionRow(
                        symbol: "camera.fill",
                        title: L("permission.camera.title"),
                        detail: L("permission.camera.detail"),
                        tag: L("permission.required"),
                        tone: .brand,
                        granted: cameraGranted
                    )
                }
                .buttonStyle(.plain)
                .softReveal(stageVisible, delay: 0.40, offsetY: 14)

                Button {
                    Haptics.selection()
                    location.requestPermission()
                } label: {
                    PermissionRow(
                        symbol: "location.fill",
                        title: L("meta.location"),
                        detail: L("permission.location.detail"),
                        tag: L("permission.recommended"),
                        tone: .sealed,
                        granted: locationGranted
                    )
                }
                .buttonStyle(.plain)
                .softReveal(stageVisible, delay: 0.48, offsetY: 14)

                PermissionRow(
                    symbol: "photo.on.rectangle",
                    title: L("permission.photos.title"),
                    detail: L("permission.photos.detail"),
                    tag: L("permission.optional"),
                    tone: .neutral,
                    granted: false
                )
                .softReveal(stageVisible, delay: 0.56, offsetY: 14)
            }

            Spacer(minLength: 4)

            Button {
                Haptics.stepAdvance()
                Task {
                    if !cameraGranted {
                        let ok = await AVCaptureDevice.requestAccess(for: .video)
                        cameraGranted = ok
                    }
                    if !locationGranted {
                        location.requestPermission()
                    }
                    withAnimation(BC.Motion.gentleSpring) {
                        step = 5
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(verbatim: L("onboarding.continue"))
                    Image(systemName: "arrow.forward")
                        .font(.subheadline.weight(.bold))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, BC.Space.lg)
            .softReveal(stageVisible, delay: 0.66, offsetY: 16)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    // MARK: - Helpers

    private func continueButton(delay: Double) -> some View {
        Button {
            advanceStep()
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: L("onboarding.continue"))
                Image(systemName: "arrow.forward")
                    .font(.subheadline.weight(.bold))
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(.bottom, BC.Space.lg)
        .softReveal(stageVisible, delay: delay, offsetY: 16)
    }

    private func advanceStep() {
        Haptics.stepAdvance()
        withAnimation(BC.Motion.gentleSpring) {
            step = min(step + 1, totalSteps - 1)
        }
    }

    private func triggerStageReveal() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            stageVisible = true
        }
    }

    private func startChainAnimation() {
        activeChainNode = 0
        Task { @MainActor in
            for i in 1...3 {
                try? await Task.sleep(for: .milliseconds(480))
                guard step == 2 else { return }
                withAnimation(BC.Motion.gentleSpring) {
                    activeChainNode = i
                }
                Haptics.splashCorner()
            }
        }
    }

    private func refreshPermissions() {
        cameraGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        let status = location.authorization
        locationGranted = status == .authorizedWhenInUse || status == .authorizedAlways
    }
}

private struct PermissionRow: View {
    let symbol: String
    let title: String
    let detail: String
    let tag: String
    let tone: StatusPill.Tone
    let granted: Bool

    var body: some View {
        HStack(alignment: .center, spacing: BC.Space.sm) {
            Image(systemName: granted ? "checkmark.circle.fill" : symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(granted ? BC.Color.sealed : BC.Color.brand)
                .frame(width: 36, height: 36)
                .background(granted ? BC.Color.sealedSoft : BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BC.Color.labelPrimary)
                    StatusPill(verbatim: granted ? L("seal.verified") : tag, tone: granted ? .sealed : tone)
                }
                Text(verbatim: detail)
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(BC.Space.sm)
        .surfaceCard()
        .overlay(
            RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                .stroke(granted ? BC.Color.sealed.opacity(0.55) : Color.clear, lineWidth: 1.2)
        )
        .animation(BC.Motion.gentleSpring, value: granted)
    }
}
