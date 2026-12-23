import SwiftUI

/// Clean, uncluttered language selection step defaulted automatically to the iPhone's system language,
/// using a single Liquid Glass dropdown trigger that opens a compact searchable 52-language picker.
struct LanguagePickerView: View {
    enum Presentation {
        case onboarding(onContinue: () -> Void)
        case settings
    }

    let presentation: Presentation

    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.dismiss) private var dismiss
    @State private var showingDropdown = false
    @State private var revealed = false

    var body: some View {
        Group {
            if case .settings = presentation {
                LanguageDropdownSheet()
            } else {
                onboardingBody
            }
        }
    }

    private var onboardingBody: some View {
        ZStack {
            AmbientCanvas(accent: BC.Color.brand, secondaryAccent: BC.Color.sealed)

            VStack(spacing: BC.Space.xl) {
                Spacer()

                // Compact globe emblem + localized welcome headline
                VStack(spacing: BC.Space.md) {
                    ZStack {
                        Circle()
                            .fill(BC.Color.brandSoft)
                            .frame(width: 78, height: 78)
                        Image(systemName: "globe")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(BC.Color.brand)
                    }
                    .softReveal(revealed, delay: 0.05, offsetY: 16, scale: 0.9)

                    Text(verbatim: L("settings.language"))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(BC.Color.labelPrimary)
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.22), value: languageManager.effectiveCode)
                        .softReveal(revealed, delay: 0.16, offsetY: 14)

                    Text(verbatim: L("onboarding.welcome.title"))
                        .font(.body)
                        .foregroundStyle(BC.Color.labelSecondary)
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.22), value: languageManager.effectiveCode)
                        .softReveal(revealed, delay: 0.26, offsetY: 12)
                }

                // Single sleek Liquid Glass dropdown card (defaults to iPhone's language)
                VStack(spacing: BC.Space.xs) {
                    Button {
                        Haptics.selection()
                        showingDropdown = true
                    } label: {
                        HStack(spacing: BC.Space.sm) {
                            Text(verbatim: languageManager.currentLanguage.flag)
                                .font(.title2)
                                .frame(width: 44, height: 44)
                                .background(BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(verbatim: languageManager.currentLanguage.nativeName)
                                        .font(.headline)
                                        .foregroundStyle(BC.Color.labelPrimary)
                                    if languageManager.isUsingSystemDefault {
                                        StatusPill(verbatim: "iPhone", tone: .brand)
                                    }
                                }
                                Text(verbatim: languageManager.currentLanguage.englishName)
                                    .font(.caption)
                                    .foregroundStyle(BC.Color.labelSecondary)
                            }

                            Spacer(minLength: 0)

                            Image(systemName: "chevron.up.chevron.down")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(BC.Color.brand)
                                .frame(width: 34, height: 34)
                                .background(BC.Color.brandSoft.opacity(0.6), in: Circle())
                        }
                        .padding(14)
                        .surfaceCard(radius: BC.Radius.lg)
                        .overlay(
                            RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                                .stroke(BC.Color.brand.opacity(0.35), lineWidth: 1.5)
                        )
                        .shadow(color: BC.Color.brand.opacity(0.10), radius: 16, y: 6)
                    }
                    .buttonStyle(.plain)

                    Text(verbatim: L("settings.language.footer"))
                        .font(.caption)
                        .foregroundStyle(BC.Color.labelTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, BC.Space.sm)
                        .padding(.top, 4)
                }
                .softReveal(revealed, delay: 0.36, offsetY: 16)

                Spacer()
                Spacer()

                if case .onboarding(let onContinue) = presentation {
                    Button {
                        withAnimation(BC.Motion.gentleSpring) {
                            languageManager.confirmInitialSelection()
                        }
                        onContinue()
                    } label: {
                        HStack(spacing: 8) {
                            Text(verbatim: L("onboarding.continue"))
                            Image(systemName: "arrow.forward")
                                .font(.subheadline.weight(.bold))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.bottom, BC.Space.lg)
                    .softReveal(revealed, delay: 0.48, offsetY: 16)
                }
            }
            .padding(.horizontal, BC.Space.xl)
        }
        .sheet(isPresented: $showingDropdown) {
            LanguageDropdownSheet()
                .environmentObject(languageManager)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onAppear {
            if !revealed { revealed = true }
        }
    }
}

/// Compact, searchable dropdown sheet listing the phone's default language plus all 52 bundled languages.
struct LanguageDropdownSheet: View {
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filteredLanguages: [AppLanguage] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return LanguageManager.all }
        return LanguageManager.all.filter {
            $0.nativeName.lowercased().contains(trimmed)
            || $0.englishName.lowercased().contains(trimmed)
            || $0.code.lowercased().contains(trimmed)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        let sys = languageManager.systemLanguage
                        Button {
                            withAnimation(BC.Motion.snappySpring) {
                                languageManager.resetToSystemDefault()
                            }
                            dismiss()
                        } label: {
                            HStack(spacing: BC.Space.sm) {
                                Text(verbatim: sys.flag).font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(verbatim: sys.nativeName)
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(BC.Color.labelPrimary)
                                        StatusPill(verbatim: "iPhone", tone: .brand)
                                    }
                                    Text(verbatim: sys.englishName)
                                        .font(.caption)
                                        .foregroundStyle(BC.Color.labelSecondary)
                                }
                                Spacer()
                                if languageManager.isUsingSystemDefault {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(BC.Color.brand)
                                }
                            }
                        }
                    }
                }

                Section {
                    ForEach(filteredLanguages) { lang in
                        let isSelected = languageManager.effectiveCode == lang.code
                        Button {
                            withAnimation(BC.Motion.snappySpring) {
                                languageManager.select(lang.code)
                            }
                            dismiss()
                        } label: {
                            HStack(spacing: BC.Space.sm) {
                                Text(verbatim: lang.flag).font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: lang.nativeName)
                                        .font(.body.weight(isSelected ? .semibold : .regular))
                                        .foregroundStyle(BC.Color.labelPrimary)
                                    Text(verbatim: lang.englishName)
                                        .font(.caption)
                                        .foregroundStyle(BC.Color.labelSecondary)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(BC.Color.brand)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle(L("settings.language"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("action.close")) { dismiss() }
                }
            }
        }
    }
}
