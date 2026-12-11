import SwiftUI

struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("burnInTime") private var burnInTime = true
    @AppStorage(RoomTemplateSettings.storageKey) private var roomTemplatesRaw = RoomTemplateSettings.defaultRaw
    @AppStorage("onboarded") private var onboarded = true
    @EnvironmentObject private var store: SubscriptionStore
    @State private var showingPaywall = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        LabeledContent("settings.language") {
                            HStack(spacing: 4) {
                                Text(verbatim: currentLanguageName)
                                Image(systemName: "arrow.up.forward.app")
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                } footer: {
                    Text("settings.language.footer")
                }

                Section("settings.subscription") {
                    Button { showingPaywall = true } label: {
                        LabeledContent("paywall.current") {
                            Text(verbatim: store.plan?.title ?? "–")
                        }
                    }
                    .foregroundStyle(.primary)
                    if store.plan != nil, let manage = AppLinks.manageSubscriptions {
                        Button("settings.manage") { openURL(manage) }
                    }
                    Button("paywall.restore") { Task { await store.restore() } }
                }

                Section {
                    Toggle("settings.burnInTime", isOn: $burnInTime)
                } footer: {
                    Text("settings.burnInTime.footer")
                }

                Section {
                    ForEach(RoomTemplate.allCases, id: \.self) { template in
                        Toggle(isOn: binding(for: template)) {
                            Label { Text(LocalizedStringKey(template.key)) } icon: { Image(systemName: template.symbol) }
                        }
                    }
                } header: {
                    Text("settings.roomTemplates")
                } footer: {
                    Text("settings.roomTemplates.footer")
                }

                Section {
                    Label {
                        Text("settings.privacy.footer")
                    } icon: {
                        Image(systemName: "lock.fill").foregroundStyle(BC.Color.sealed)
                    }
                    .font(.subheadline)
                    NavigationLink("settings.howSealing") { SealingExplainerView() }
                    Button("settings.showWelcome") { onboarded = false }
                }

                Section {
                } footer: {
                    Text(verbatim: DeviceInfo.appVersion)
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("tab.settings")
            .sheet(isPresented: $showingPaywall) { PaywallView().environmentObject(store) }
        }
    }

    private var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale.current.localizedString(forIdentifier: code) ?? code
    }

    private func binding(for template: RoomTemplate) -> Binding<Bool> {
        Binding(
            get: { RoomTemplateSettings.decode(roomTemplatesRaw).contains(template) },
            set: { on in
                var set = RoomTemplateSettings.decode(roomTemplatesRaw)
                if on { set.insert(template) } else { set.remove(template) }
                roomTemplatesRaw = RoomTemplateSettings.encode(set)
            }
        )
    }
}

/// Plain-language explanation of what "sealed" means and how anyone can check a report.
struct SealingExplainerView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BC.Space.lg) {
                Image("IllustrationReport")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 220)
                    .frame(maxWidth: .infinity)
                step(1, "sealing.step1.title", "sealing.step1.body", "camera.fill")
                step(2, "sealing.step2.title", "sealing.step2.body", "link")
                step(3, "sealing.step3.title", "sealing.step3.body", "checkmark.seal.fill")
                Text("report.howToVerify")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(BC.Space.lg)
        }
        .background(BC.Color.bgPrimary)
        .navigationTitle("settings.howSealing")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ number: Int, _ title: LocalizedStringKey, _ body: LocalizedStringKey, _ symbol: String) -> some View {
        HStack(alignment: .top, spacing: BC.Space.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(BC.Color.brand)
                .frame(width: 44, height: 44)
                .background(BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(body).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(BC.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
    }
}
