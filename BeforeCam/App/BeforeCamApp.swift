import SwiftData
import SwiftUI

@main
struct BeforeCamApp: App {
    @AppStorage("onboarded_v3") private var onboarded = false
    @StateObject private var store = SubscriptionStore()
    @StateObject private var languageManager = LanguageManager.shared
    @State private var splashDone = false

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
    @State private var showingQuickCamera = false

    /// Most relevant stay to launch directly into from the floating Camera FAB.
    private var activeStay: Stay? {
        stays.first(where: { $0.bucket() == .now }) ?? stays.first
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView {
                Tab(L("tab.stays"), systemImage: "house") { StaysListView() }
                Tab(L("tab.timeline"), systemImage: "clock") { EvidenceTimelineView() }
                Tab(L("tab.reports"), systemImage: "doc.richtext") { ReportsView() }
                Tab(L("tab.settings"), systemImage: "gearshape") { SettingsView() }
            }

            // Signature Floating Electric-Blue Camera Action Button (matching Figma 03 / 08 / 11)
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
            .padding(.bottom, 68)
            .accessibilityLabel(Text(verbatim: L("capture.photo")))
        }
        .fullScreenCover(isPresented: $showingQuickCamera) {
            CaptureView(stay: activeStay, phase: .checkIn, startRoom: nil)
                .environmentObject(store)
        }
    }
}
