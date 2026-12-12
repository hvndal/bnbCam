import SwiftData
import SwiftUI

@main
struct BeforeCamApp: App {
    @AppStorage("onboarded_v3") private var onboarded = false
    @AppStorage("appAppearance") private var appearanceRaw = AppAppearance.automatic.rawValue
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
                        withAnimation(.easeInOut(duration: 0.45)) {
                            splashDone = true
                        }
                    }
                    .transition(.opacity)
                } else if !languageManager.hasSelectedLanguage && !onboarded {
                    LanguagePickerView(presentation: .onboarding {})
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else if !onboarded {
                    OnboardingView {
                        withAnimation(BC.Motion.gentleSpring) {
                            onboarded = true
                        }
                    }
                    .transition(.opacity)
                } else {
                    RootView()
                        .id("root-\(languageManager.effectiveCode)")
                        .transition(.opacity)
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
    @Query(sort: \Stay.checkIn, order: .reverse) private var stays: [Stay]
    @EnvironmentObject private var store: SubscriptionStore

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
                .buttonStyle(.plain)
                .padding(.trailing, 18)
                .padding(.bottom, 86)
                .accessibilityLabel(Text(verbatim: L("capture.photo")))
                .transition(.scale(scale: 0.78).combined(with: .opacity))
            }
        }
        .animation(BC.Motion.snappySpring, value: showsFloatingCameraFAB)
        .fullScreenCover(isPresented: $showingQuickCamera) {
            CaptureView(stay: activeStay, phase: .checkIn, startRoom: nil)
                .environmentObject(store)
        }
    }
}
