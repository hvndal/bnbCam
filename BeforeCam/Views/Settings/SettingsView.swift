import StoreKit
import SwiftUI

struct SettingsView: View {
    @Binding var path: NavigationPath

    init(path: Binding<NavigationPath> = .constant(NavigationPath())) {
        _path = path
    }

    @Environment(\.openURL) private var openURL
    @AppStorage("appAppearance") private var appearanceRaw = AppAppearance.automatic.rawValue
    @AppStorage("burnInTime") private var burnInTime = true
    @AppStorage("burnInLocation") private var burnInLocation = true
    @AppStorage(ReminderScheduler.cleanupKey) private var cleanupDays = 0
    @AppStorage(CaptureRecorder.autoSaveKey) private var autoSaveToPhotos = false
    @AppStorage(ReminderScheduler.storageKey) private var remindersEnabled = false
    @AppStorage("inspectorName") private var inspectorName = ""
    @AppStorage(RoomTemplateSettings.storageKey) private var roomTemplatesRaw = RoomTemplateSettings.defaultRaw
    @AppStorage("onboarded_v3") private var onboarded = true
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var showingPaywall = false
    @State private var showingLanguageDropdown = false
    @State private var restoring = false
    @State private var restoreMessage: String?
    /// Developer switches show in debug builds only, never in App Review Sandbox or Production.
    @State private var showDeveloper = false
    @State private var freeProofUsed = FreeProof.isUsed
    @AppStorage(UserRole.storageKey) private var roleRaw = ""

    private var selectedTemplateCount: Int {
        RoomTemplateSettings.decode(roomTemplatesRaw).count
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                // GENERAL
                Section {
                    Button {
                        Haptics.selection()
                        showingLanguageDropdown = true
                    } label: {
                        LabeledContent {
                            HStack(spacing: 6) {
                                Text(verbatim: languageManager.currentLanguage.flag)
                                Text(verbatim: languageManager.currentLanguage.nativeName)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(BC.Color.brand)
                            }
                            .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text(verbatim: L("settings.language"))
                            } icon: {
                                SettingsIconBadge(symbol: "globe", tint: BC.Color.brand)
                            }
                        }
                    }
                    .foregroundStyle(.primary)

                    Picker(selection: $appearanceRaw) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(verbatim: mode.title).tag(mode.rawValue)
                        }
                    } label: {
                        Label {
                            Text(verbatim: L("settings.appearance"))
                        } icon: {
                            SettingsIconBadge(symbol: "sparkles", tint: BC.Color.brand)
                        }
                    }
                    .onChange(of: appearanceRaw) { _, _ in Haptics.selection() }
                } footer: {
                    Text(verbatim: L("settings.language.footer"))
                }

                // SUBSCRIPTION
                Section(L("settings.subscription")) {
                    Button {
                        Haptics.tap()
                        showingPaywall = true
                    } label: {
                        LabeledContent {
                            Text(verbatim: store.plan?.title ?? "–")
                                .foregroundStyle(store.plan == nil ? BC.Color.labelSecondary : BC.Color.sealed)
                        } label: {
                            Label {
                                Text(verbatim: L("paywall.current"))
                            } icon: {
                                SettingsIconBadge(symbol: "crown.fill", tint: BC.Color.brand)
                            }
                        }
                    }
                    .foregroundStyle(.primary)

                    if store.plan != nil, let manage = AppLinks.manageSubscriptions {
                        Button {
                            openURL(manage)
                        } label: {
                            Label {
                                Text(verbatim: L("settings.manage"))
                            } icon: {
                                SettingsIconBadge(symbol: "creditcard.fill", tint: BC.Color.brand)
                            }
                        }
                    }

                    Button {
                        Haptics.tap()
                        restoring = true
                        Task {
                            defer { restoring = false }
                            do {
                                if try await store.restore() {
                                    Haptics.success()
                                    restoreMessage = L("paywall.current") + ": " + (store.plan?.title ?? "–")
                                } else {
                                    Haptics.warning()
                                    restoreMessage = "No previous purchases were found for this Apple Account."
                                }
                            } catch {
                                Haptics.error()
                                restoreMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        HStack {
                            Label {
                                Text(verbatim: L("paywall.restore"))
                            } icon: {
                                SettingsIconBadge(symbol: "arrow.clockwise", tint: BC.Color.sealed)
                            }
                            if restoring {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(restoring)
                }

                // CAPTURE
                Section {
                    Toggle(isOn: $burnInLocation) {
                        Label {
                            Text(verbatim: L("settings.burnInLocation"))
                        } icon: {
                            SettingsIconBadge(symbol: "location.fill", tint: BC.Color.brand)
                        }
                    }
                    .onChange(of: burnInLocation) { _, _ in Haptics.selection() }

                    Toggle(isOn: $autoSaveToPhotos) {
                        Label {
                            Text(verbatim: L("settings.autoSave"))
                        } icon: {
                            SettingsIconBadge(symbol: "photo.on.rectangle.angled", tint: BC.Color.sealed)
                        }
                    }
                    .onChange(of: autoSaveToPhotos) { _, _ in Haptics.selection() }

                    Toggle(isOn: $remindersEnabled) {
                        Label {
                            Text(verbatim: L("settings.reminders"))
                        } icon: {
                            SettingsIconBadge(symbol: "bell.badge.fill", tint: BC.Color.warning)
                        }
                    }
                    .onChange(of: remindersEnabled) { _, _ in Haptics.selection() }

                    Picker(selection: $cleanupDays) {
                        Text(verbatim: L("settings.cleanup.off")).tag(0)
                        Text(verbatim: Formatters.days(60)).tag(60)
                        Text(verbatim: Formatters.days(90)).tag(90)
                    } label: {
                        Label {
                            Text(verbatim: L("settings.cleanup"))
                        } icon: {
                            SettingsIconBadge(symbol: "archivebox.fill", tint: BC.Color.rust)
                        }
                    }
                    .onChange(of: cleanupDays) { _, _ in Haptics.selection() }

                    NavigationLink {
                        RoomTemplatesSettingsView(roomTemplatesRaw: $roomTemplatesRaw)
                    } label: {
                        LabeledContent {
                            Text(verbatim: Formatters.count(selectedTemplateCount))
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text(verbatim: L("settings.roomTemplates"))
                            } icon: {
                                SettingsIconBadge(symbol: "square.grid.2x2.fill", tint: BC.Color.brand)
                            }
                        }
                    }
                } footer: {
                    Text(verbatim: L("settings.capture.footer"))
                }

                // REPORT BRANDING
                Section {
                    HStack(spacing: 12) {
                        SettingsIconBadge(symbol: "building.2.fill", tint: BC.Color.brand)
                        TextField(L("settings.inspector.placeholder"), text: $inspectorName)
                            .textInputAutocapitalization(.words)
                    }
                } header: {
                    Text(verbatim: L("settings.branding"))
                }

                // PRIVACY & VERIFICATION
                Section {
                    Label {
                        Text(verbatim: L("settings.privacy.footer"))
                    } icon: {
                        SettingsIconBadge(symbol: "lock.fill", tint: BC.Color.sealed)
                    }
                    .font(.subheadline)

                    NavigationLink {
                        VerifyPhotoView()
                    } label: {
                        Label {
                            Text(verbatim: L("settings.verifyPhoto"))
                        } icon: {
                            SettingsIconBadge(symbol: "checkmark.shield.fill", tint: BC.Color.sealed)
                        }
                    }

                    NavigationLink {
                        SealingExplainerView()
                    } label: {
                        Label {
                            Text(verbatim: L("settings.howSealing"))
                        } icon: {
                            SettingsIconBadge(symbol: "link", tint: BC.Color.brand)
                        }
                    }

                    Button {
                        Haptics.stepAdvance()
                        onboarded = false
                    } label: {
                        Label {
                            Text(verbatim: L("settings.showWelcome"))
                        } icon: {
                            SettingsIconBadge(symbol: "arrow.counterclockwise", tint: BC.Color.brand)
                        }
                    }
                }

                if showDeveloper {
                    Section {
                        Toggle(isOn: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
                            Label {
                                Text(verbatim: "Replay onboarding")
                            } icon: {
                                SettingsIconBadge(symbol: "play.rectangle", tint: BC.Color.labelSecondary)
                            }
                        }
                        Toggle(isOn: Binding(
                            get: { !freeProofUsed },
                            set: { available in
                                if available { FreeProof.reset() } else { FreeProof.markUsed() }
                                freeProofUsed = FreeProof.isUsed
                            }
                        )) {
                            Label {
                                Text(verbatim: "Free first photo available")
                            } icon: {
                                SettingsIconBadge(symbol: "gift", tint: BC.Color.labelSecondary)
                            }
                        }
                        LabeledContent {
                            Text(verbatim: UserRole(rawValue: roleRaw)?.title ?? "–")
                        } label: {
                            Text(verbatim: "Quick Setup role")
                        }
                    } header: {
                        Text(verbatim: "Developer")
                    } footer: {
                        Text(verbatim: "Shown only in debug and TestFlight builds. Turning on Replay onboarding restarts the launch, onboarding and first-photo flow right away.")
                    }
                }

                Section {
                } footer: {
                    Text(verbatim: DeviceInfo.appVersion)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 84)
                }
            }
            // Hide the form's own grey so the shared brand canvas shows; grouped rows keep their opaque fill.
            .scrollContentBackground(.hidden)
            .brandCanvas()
            .navigationTitle(L("tab.settings"))
            .task {
                #if DEBUG
                showDeveloper = true
                #else
                showDeveloper = false
                #endif
                freeProofUsed = FreeProof.isUsed
            }
            .alert(L("paywall.restore"), isPresented: Binding(get: { restoreMessage != nil }, set: { if !$0 { restoreMessage = nil } })) {
                Button(L("action.ok"), role: .cancel) {}
            } message: {
                Text(restoreMessage ?? "")
            }
            .sheet(isPresented: $showingPaywall) { PaywallView().environmentObject(store) }
            .sheet(isPresented: $showingLanguageDropdown) {
                LanguageDropdownSheet()
                    .environmentObject(languageManager)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }
}

/// Dedicated pushed Room & Area Templates selector (Core Rooms | Other Areas) keeping Settings clean.
struct RoomTemplatesSettingsView: View {
    @Binding var roomTemplatesRaw: String
    @State private var category: RoomCategory = .core

    var body: some View {
        Form {
            Section {
                Picker(L("roomcat.picker"), selection: $category) {
                    ForEach(RoomCategory.allCases) { cat in
                        Text(verbatim: cat.title).tag(cat)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .onChange(of: category) { _, _ in Haptics.selection() }

                let templates = category == .core ? RoomTemplate.coreTemplates : RoomTemplate.otherTemplates
                ForEach(templates, id: \.self) { template in
                    Toggle(isOn: binding(for: template)) {
                        Label(template.localizedTitle, systemImage: template.symbol)
                    }
                }
            } footer: {
                Text(verbatim: L("settings.roomTemplates.footer"))
            }
        }
        .navigationTitle(L("settings.roomTemplates"))
        .navigationBarTitleDisplayMode(.inline)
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
        .brandCanvas()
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
