import SwiftData
import SwiftUI

@main
struct BeforeCamApp: App {
    @AppStorage("onboarded") private var onboarded = false
    @StateObject private var store = SubscriptionStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if onboarded {
                    RootView()
                } else {
                    OnboardingView { onboarded = true }
                }
            }
            .tint(BC.Color.brand)
            .environmentObject(store)
        }
        .modelContainer(for: [Stay.self, Room.self, Capture.self])
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("tab.stays", systemImage: "house") { StaysListView() }
            Tab("tab.timeline", systemImage: "clock") { EvidenceTimelineView() }
            Tab("tab.reports", systemImage: "doc.richtext") { ReportsView() }
            Tab("tab.settings", systemImage: "gearshape") { SettingsView() }
        }
    }
}
