import SwiftUI

/// Dedicated live 52-language picker shown right after the launch reveal and from Settings.
/// Every tap switches the entire app's copy immediately with tactile selection feedback.
struct LanguagePickerView: View {
    enum Presentation {
        case onboarding(onContinue: () -> Void)
        case settings
    }

    let presentation: Presentation

    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var revealed = false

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
        ZStack {
            AmbientCanvas(accent: BC.Color.brand, secondaryAccent: BC.Color.sealed)

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, BC.Space.xl)
                    .padding(.top, isSettings ? BC.Space.md : BC.Space.xl)
                    .padding(.bottom, BC.Space.md)

                searchBar
                    .padding(.horizontal, BC.Space.xl)
                    .padding(.bottom, BC.Space.sm)
                    .softReveal(revealed, delay: 0.24, offsetY: 12)

                ScrollView {
                    VStack(alignment: .leading, spacing: BC.Space.md) {
                        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            quickPicksGrid
                                .softReveal(revealed, delay: 0.32, offsetY: 16)
                        }

                        VStack(spacing: 8) {
                            ForEach(filteredLanguages) { lang in
                                languageRow(lang)
                            }
                        }
                        .softReveal(revealed, delay: 0.42, offsetY: 18)
                    }
                    .padding(.horizontal, BC.Space.xl)
                    .padding(.top, BC.Space.xs)
                    .padding(.bottom, isSettings ? BC.Space.xxl : 116)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if case .onboarding(let onContinue) = presentation {
                VStack(spacing: 0) {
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
                    .padding(.horizontal, BC.Space.xl)
                    .padding(.top, BC.Space.sm)
                    .padding(.bottom, BC.Space.md)
                }
                .background(
                    LinearGradient(
                        colors: [BC.Color.bgPrimary.opacity(0), BC.Color.bgPrimary.opacity(0.95), BC.Color.bgPrimary],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                )
                .softReveal(revealed, delay: 0.50, offsetY: 20)
            }
        }
        .navigationTitle(isSettings ? L("settings.language") : "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !revealed {
                revealed = true
            }
        }
    }

    private var isSettings: Bool {
        if case .settings = presentation { return true }
        return false
    }

    private var header: some View {
        VStack(spacing: BC.Space.sm) {
            if !isSettings {
                ZStack {
                    Circle()
                        .fill(BC.Color.brandSoft)
                        .frame(width: 64, height: 64)
                    Image(systemName: "globe")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(BC.Color.brand)
                }
                .softReveal(revealed, delay: 0.04, offsetY: 14, scale: 0.88)
            }

            Text(verbatim: L("settings.language"))
                .font(isSettings ? .title2.bold() : .largeTitle.bold())
                .multilineTextAlignment(.center)
                .foregroundStyle(BC.Color.labelPrimary)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.24), value: languageManager.effectiveCode)
                .softReveal(revealed, delay: 0.12, offsetY: 14)

            // Live translated preview pill showing immediate response when user taps a language
            HStack(spacing: 8) {
                Text(verbatim: languageManager.currentLanguage.flag)
                Text(verbatim: languageManager.currentLanguage.nativeName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Text(verbatim: "·")
                    .foregroundStyle(BC.Color.labelTertiary)
                Text(verbatim: "52")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BC.Color.brand)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(BC.Color.brandSoft, in: Capsule())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .surfaceCard(radius: 20)
            .softReveal(revealed, delay: 0.18, offsetY: 12)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(BC.Color.labelTertiary)
            TextField(L("settings.language"), text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                    Haptics.selection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(BC.Color.labelTertiary)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .surfaceCard(radius: 14)
    }

    private var quickPicksGrid: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(languageManager.quickPickLanguages) { lang in
                    let isSelected = languageManager.effectiveCode == lang.code
                    Button {
                        withAnimation(BC.Motion.snappySpring) {
                            languageManager.select(lang.code)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(verbatim: lang.flag)
                            Text(verbatim: lang.nativeName)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .foregroundStyle(isSelected ? .white : BC.Color.labelPrimary)
                        .background {
                            if isSelected {
                                Capsule().fill(BC.Color.brandGradient)
                            } else {
                                Capsule().fill(BC.Color.bgSecondary)
                                    .overlay(Capsule().stroke(BC.Color.separator, lineWidth: 0.8))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func languageRow(_ lang: AppLanguage) -> some View {
        let isSelected = languageManager.effectiveCode == lang.code
        return Button {
            withAnimation(BC.Motion.snappySpring) {
                languageManager.select(lang.code)
            }
            if isSettings {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(220))
                    dismiss()
                }
            }
        } label: {
            HStack(spacing: BC.Space.sm) {
                Text(verbatim: lang.flag)
                    .font(.title2)
                    .frame(width: 36, height: 36)
                    .background(isSelected ? BC.Color.brandSoft : BC.Color.bgGrouped, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: lang.nativeName)
                        .font(.body.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(BC.Color.labelPrimary)
                    Text(verbatim: lang.englishName)
                        .font(.caption)
                        .foregroundStyle(BC.Color.labelSecondary)
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? BC.Color.brand : BC.Color.labelTertiary.opacity(0.6))
                    .scaleEffect(isSelected ? 1.05 : 0.92)
            }
            .padding(.horizontal, BC.Space.md)
            .padding(.vertical, 11)
            .surfaceCard(radius: BC.Radius.md)
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                    .stroke(isSelected ? BC.Color.brand : Color.clear, lineWidth: 1.8)
            )
            .background(
                RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                    .fill(isSelected ? BC.Color.brandSoft.opacity(0.35) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}
