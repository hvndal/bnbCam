import SwiftUI

struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("burnInTime") private var burnInTime = true
    @AppStorage(CaptureRecorder.autoSaveKey) private var autoSaveToPhotos = false
    @AppStorage(ReminderScheduler.storageKey) private var remindersEnabled = false
    @AppStorage("inspectorName") private var inspectorName = ""
    @AppStorage(RoomTemplateSettings.storageKey) private var roomTemplatesRaw = RoomTemplateSettings.defaultRaw
    @AppStorage("onboarded_v3") private var onboarded = true
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var showingPaywall = false
    @State private var showingLanguageDropdown = false
    @State private var templateCategory: RoomCategory = .core
    @State private var restoring = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        Haptics.selection()
                        showingLanguageDropdown = true
                    } label: {
                        LabeledContent(L("settings.language")) {
                            HStack(spacing: 6) {
                                Text(verbatim: languageManager.currentLanguage.flag)
                                Text(verbatim: languageManager.currentLanguage.nativeName)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(BC.Color.brand)
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                } footer: {
                    Text(verbatim: L("settings.language.footer"))
                }

                Section(L("settings.subscription")) {
                    Button {
                        Haptics.tap()
                        showingPaywall = true
                    } label: {
                        LabeledContent(L("paywall.current")) {
                            Text(verbatim: store.plan?.title ?? "–")
                                .foregroundStyle(store.plan == nil ? BC.Color.labelSecondary : BC.Color.sealed)
                        }
                    }
                    .foregroundStyle(.primary)

                    if store.plan != nil, let manage = AppLinks.manageSubscriptions {
                        Button(L("settings.manage")) { openURL(manage) }
                    }

                    Button {
                        Haptics.tap()
                        restoring = true
                        Task {
                            defer { restoring = false }
                            if (try? await store.restore()) == true {
                                Haptics.success()
                            } else {
                                Haptics.warning()
                            }
                        }
                    } label: {
                        HStack {
                            Text(verbatim: L("paywall.restore"))
                            if restoring {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(restoring)
                }

                Section {
                    Toggle(L("settings.burnInTime"), isOn: $burnInTime)
                        .onChange(of: burnInTime) { _, _ in Haptics.selection() }

                    Toggle("Auto-save sealed photos to Photos", isOn: $autoSaveToPhotos)
                        .onChange(of: autoSaveToPhotos) { _, _ in Haptics.selection() }

                    Toggle("Check-in & check-out reminders", isOn: $remindersEnabled)
                        .onChange(of: remindersEnabled) { _, _ in Haptics.selection() }
                } footer: {
                    Text(verbatim: L("settings.burnInTime.footer"))
                }

                Section {
                    TextField("Inspector or company name (for PDF reports)", text: $inspectorName)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text(verbatim: "Report Branding")
                }

                Section {
                    Picker("Area category", selection: $templateCategory) {
                        ForEach(RoomCategory.allCases) { cat in
                            Text(verbatim: cat.title).tag(cat)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .onChange(of: templateCategory) { _, _ in Haptics.selection() }

                    let templates = templateCategory == .core ? RoomTemplate.coreTemplates : RoomTemplate.otherTemplates
                    ForEach(templates, id: \.self) { template in
                        Toggle(isOn: binding(for: template)) {
                            Label(template.localizedTitle, systemImage: template.symbol)
                        }
                    }
                } header: {
                    Text(verbatim: L("settings.roomTemplates"))
                } footer: {
                    Text(verbatim: L("settings.roomTemplates.footer"))
                }

                Section {
                    Label {
                        Text(verbatim: L("settings.privacy.footer"))
                    } icon: {
                        Image(systemName: "lock.fill").foregroundStyle(BC.Color.sealed)
                    }
                    .font(.subheadline)
                    NavigationLink("Verify any photo") { VerifyPhotoView() }
                    NavigationLink(L("settings.howSealing")) { SealingExplainerView() }
                    Button(L("settings.showWelcome")) {
                        Haptics.stepAdvance()
                        languageManager.hasSelectedLanguage = false
                        onboarded = false
                    }
                }

                Section {
                } footer: {
                    Text(verbatim: DeviceInfo.appVersion)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 84)
                }
            }
            .navigationTitle(L("tab.settings"))
            .sheet(isPresented: $showingPaywall) { PaywallView().environmentObject(store) }
            .sheet(isPresented: $showingLanguageDropdown) {
                LanguageDropdownSheet()
                    .environmentObject(languageManager)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func binding(for template: RoomTemplate) -> Binding<Bool> {
        Binding(
            get: { RoomTemplateSettings.decode(roomTemplatesRaw).contains(template) },
            set: { on in
                Haptics.selection()
                var set = RoomTemplateSettings.decode(roomTemplatesRaw)
                if on { set.insert(template) } else { set.remove(template) }
                roomTemplatesRaw = RoomTemplateSettings.encode(set)
            }
        )
    }
}

/// Plain-language explanation of what "sealed" means and how anyone can check a report.
struct SealingExplainerView: View {
    @State private var revealed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BC.Space.lg) {
                IllustrationStage(imageName: "IllustrationSealChain", size: 200)
                    .frame(maxWidth: .infinity)
                    .softReveal(revealed, delay: 0.05)

                step(1, L("sealing.step1.title"), L("sealing.step1.body"), "camera.fill")
                    .softReveal(revealed, delay: 0.16)
                step(2, L("sealing.step2.title"), L("sealing.step2.body"), "link")
                    .softReveal(revealed, delay: 0.26)
                step(3, L("sealing.step3.title"), L("sealing.step3.body"), "checkmark.seal.fill")
                    .softReveal(revealed, delay: 0.36)

                Text(verbatim: L("report.howToVerify"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 84)
                    .softReveal(revealed, delay: 0.44)
            }
            .padding(BC.Space.lg)
        }
        .background(BC.Color.bgPrimary)
        .navigationTitle(L("settings.howSealing"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { revealed = true }
    }

    private func step(_ number: Int, _ title: String, _ body: String, _ symbol: String) -> some View {
        HStack(alignment: .top, spacing: BC.Space.md) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BC.Color.brand)
                .frame(width: 44, height: 44)
                .background(BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title).font(.headline)
                Text(verbatim: body).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(BC.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
    }
}
