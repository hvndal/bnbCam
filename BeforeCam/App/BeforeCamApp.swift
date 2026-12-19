import SwiftData
import SwiftUI

@main
struct BeforeCamApp: App {
    @AppStorage("onboarded_v3") private var onboarded = false
    @AppStorage("appAppearance") private var appearanceRaw = AppAppearance.automatic.rawValue
    @AppStorage(RootView.pendingFirstProofKey) private var pendingFirstProof = false
    @StateObject private var store = SubscriptionStore()
    @StateObject private var languageManager = LanguageManager.shared
    @State private var splashDone = false

    private var colorScheme: ColorScheme? {
        AppAppearance(rawValue: appearanceRaw)?.colorScheme
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if !splashDone {
                    SplashRevealView(quickMode: onboarded) {
                        withAnimation(BC.Motion.page) {
                            splashDone = true
                        }
                    }
                    .transition(.stageChange)
                } else if !onboarded {
                    // Three screens, no typing; the language follows the iPhone and can be changed from the globe.
                    OnboardingView {
                        // Straight on to one real sealed photo (the free "aha"), not to a paywall.
                        pendingFirstProof = !FreeProof.isUsed
                        withAnimation(BC.Motion.page) {
                            onboarded = true
                        }
                    }
                    .id("onboarding-\(languageManager.effectiveCode)-\(languageManager.revision)")
                    .transition(.stageChange)
                } else {
                    RootView()
                        .id("root-\(languageManager.effectiveCode)-\(languageManager.revision)")
                        .transition(.stageChange)
                }
            }
            .onChange(of: onboarded) { _, isOnboarded in
                if !isOnboarded {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        splashDone = false
                    }
                }
            }
            .preferredColorScheme(colorScheme)
            .tint(BC.Color.brand)
            .environmentObject(store)
            .environmentObject(languageManager)
            .environment(\.locale, languageManager.locale)
            .environment(\.layoutDirection, languageManager.layoutDirection)
        }
        .modelContainer(for: [Stay.self, Room.self, Capture.self])
    }
}

struct RootView: View {
    static let pendingFirstProofKey = "pendingFirstProof"

    @Query(sort: \Stay.checkIn, order: .reverse) private var stays: [Stay]
    @EnvironmentObject private var store: SubscriptionStore
    @AppStorage(RootView.pendingFirstProofKey) private var pendingFirstProof = false
    @State private var showingFirstProof = false

    @State private var selectedTab = 0
    @State private var staysPath = NavigationPath()
    @State private var timelinePath = NavigationPath()
    @State private var reportsPath = NavigationPath()
    @State private var settingsPath = NavigationPath()
    @State private var showingQuickCamera = false

    /// Most relevant stay to launch directly into from the floating Camera FAB.
    private var activeStay: Stay? {
        stays.first(where: { $0.bucket() == .now }) ?? stays.first
    }

    /// Hide the floating Camera FAB whenever a child detail view is pushed so it never overlaps toolbars/buttons.
    private var showsFloatingCameraFAB: Bool {
        switch selectedTab {
        case 0: return staysPath.isEmpty
        case 1: return timelinePath.isEmpty
        case 2: return reportsPath.isEmpty
        case 3: return settingsPath.isEmpty
        default: return true
        }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView(selection: $selectedTab) {
                Tab(L("tab.stays"), systemImage: "house", value: 0) {
                    StaysListView(path: $staysPath)
                }
                Tab(L("tab.timeline"), systemImage: "clock", value: 1) {
                    EvidenceTimelineView(path: $timelinePath)
                }
                Tab(L("tab.reports"), systemImage: "doc.richtext", value: 2) {
                    ReportsView(path: $reportsPath)
                }
                Tab(L("tab.settings"), systemImage: "gearshape", value: 3) {
                    SettingsView(path: $settingsPath)
                }
            }

            if showsFloatingCameraFAB {
                Button {
                    Haptics.tap()
                    showingQuickCamera = true
                } label: {
                    ZStack {
                        Circle()
                            .fill(BC.Color.brandGradient)
                            .frame(width: 58, height: 58)
                            .shadow(color: BC.Color.brand.opacity(0.42), radius: 14, y: 6)
                            .overlay(Circle().stroke(.white.opacity(0.28), lineWidth: 1.2))
                        Image(systemName: "camera.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(FabPressStyle())
                .background { if !FreeProof.isUsed { FabHalo() } }
                .padding(.trailing, 18)
                .padding(.bottom, 86)
                .accessibilityLabel(Text(verbatim: L("capture.photo")))
                .transition(.scale(scale: 0.78).combined(with: .opacity))
            }
        }
        .animation(BC.Motion.snappySpring, value: showsFloatingCameraFAB)
        .onChange(of: selectedTab) { _, _ in Haptics.selection() }
        .fullScreenCover(isPresented: $showingQuickCamera) {
            CaptureView(stay: activeStay, phase: .checkIn, startRoom: nil)
                .environmentObject(store)
        }
        .fullScreenCover(isPresented: $showingFirstProof) {
            CaptureView(stay: stays.first, phase: .checkIn, startRoom: nil, firstProof: true)
                .environmentObject(store)
        }
        .task {
            guard pendingFirstProof else { return }
            pendingFirstProof = false
            // Let the page turn finish and the tab view settle, so the camera slides up over real content.
            try? await Task.sleep(for: .milliseconds(750))
            if FreeProof.allowsCapture(plan: store.plan) { showingFirstProof = true }
        }
    }
}

/// A slow ring that breathes out from the camera button until the first free proof is used: an invitation, not a nag.
struct FabHalo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var out = false

    var body: some View {
        Circle()
            .stroke(BC.Color.brand.opacity(0.45), lineWidth: 2)
            .frame(width: 58, height: 58)
            .scaleEffect(out ? 1.55 : 1)
            .opacity(out ? 0 : 0.7)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 2.4).repeatForever(autoreverses: false)) { out = true }
            }
    }
}
