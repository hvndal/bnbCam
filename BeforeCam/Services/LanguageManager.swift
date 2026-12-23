import Combine
import Foundation
import SwiftUI

/// Represents one of the 52 languages bundled in Localizable.xcstrings.
struct AppLanguage: Identifiable, Hashable {
    let code: String
    let nativeName: String
    let englishName: String
    let flag: String
    let isRTL: Bool

    var id: String { code }
}

/// Live in-app language manager supporting all 52 bundled languages without restarting.
@MainActor
final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    private static let storageKey = "appLanguageCode"
    private static let chosenKey = "hasSelectedLanguage_v3"

    @Published var selectedCode: String {
        didSet {
            UserDefaults.standard.set(selectedCode, forKey: Self.storageKey)
            if selectedCode.isEmpty {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.set([selectedCode], forKey: "AppleLanguages")
            }
            revision += 1
        }
    }

    @Published var hasSelectedLanguage: Bool {
        didSet {
            UserDefaults.standard.set(hasSelectedLanguage, forKey: Self.chosenKey)
        }
    }

    @Published private(set) var revision: Int = 0

    /// The resolved language code currently active (falling back to best device match).
    var effectiveCode: String {
        if !selectedCode.isEmpty, Self.supportedCodes.contains(selectedCode) {
            return selectedCode
        }
        return Self.detectSystemLanguageCode()
    }

    var locale: Locale {
        Locale(identifier: effectiveCode)
    }

    var currentLanguage: AppLanguage {
        Self.all.first { $0.code == effectiveCode } ?? Self.all[0]
    }

    var layoutDirection: LayoutDirection {
        currentLanguage.isRTL ? .rightToLeft : .leftToRight
    }

    /// Direct .lproj bundle fallback for localized string lookups.
    var bundle: Bundle {
        let code = effectiveCode
        let candidates = [
            code,
            code.replacingOccurrences(of: "-", with: "_"),
            code.split(separator: "-").first.map(String.init) ?? code,
            "en"
        ]
        for candidate in candidates {
            if let path = Bundle.main.path(forResource: candidate, ofType: "lproj"),
               let b = Bundle(path: path) {
                return b
            }
        }
        return .main
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.storageKey) ?? ""
        self.selectedCode = saved
        self.hasSelectedLanguage = UserDefaults.standard.bool(forKey: Self.chosenKey)
    }

    /// True when the app is following the iPhone's system language by default.
    var isUsingSystemDefault: Bool {
        selectedCode.isEmpty || selectedCode == Self.detectSystemLanguageCode()
    }

    var systemLanguage: AppLanguage {
        let code = Self.detectSystemLanguageCode()
        return Self.all.first { $0.code == code } ?? Self.all[0]
    }

    func select(_ code: String) {
        if code == Self.detectSystemLanguageCode() && selectedCode.isEmpty {
            Haptics.selection()
            return
        }
        selectedCode = code
        Haptics.selection()
    }

    func resetToSystemDefault() {
        selectedCode = ""
        Haptics.selection()
    }

    func confirmInitialSelection() {
        hasSelectedLanguage = true
        Haptics.stepAdvance()
    }

    /// Curated popular / quick-pick languages pinned above the full 52-language list.
    var quickPickLanguages: [AppLanguage] {
        let detected = Self.detectSystemLanguageCode()
        let defaults = ["en", "es", "fr", "de", "it", "pt-BR", "ja", "ko", "zh-Hans", "hi", "pa", "ar"]
        var orderedCodes: [String] = []
        if Self.supportedCodes.contains(detected) {
            orderedCodes.append(detected)
        }
        for c in defaults where !orderedCodes.contains(c) {
            orderedCodes.append(c)
        }
        return orderedCodes.compactMap { code in Self.all.first { $0.code == code } }
    }

    static func detectSystemLanguageCode() -> String {
        for preferred in Locale.preferredLanguages {
            if supportedCodes.contains(preferred) { return preferred }
            if preferred.hasPrefix("zh-Hans") || preferred.hasPrefix("zh-CN") || preferred.hasPrefix("zh-SG") { return "zh-Hans" }
            if preferred.hasPrefix("zh-Hant") || preferred.hasPrefix("zh-TW") || preferred.hasPrefix("zh-HK") { return "zh-Hant" }
            if preferred.hasPrefix("pt-BR") { return "pt-BR" }
            if preferred.hasPrefix("pt") { return "pt-PT" }
            if preferred.hasPrefix("en-GB") { return "en-GB" }
            if preferred.hasPrefix("en-AU") { return "en-AU" }
            if preferred.hasPrefix("en-CA") { return "en-CA" }
            if preferred.hasPrefix("fr-CA") { return "fr-CA" }
            if preferred.hasPrefix("es-MX") || preferred.hasPrefix("es-419") { return "es-419" }
            let base = String(preferred.split(separator: "-").first ?? "")
            if supportedCodes.contains(base) { return base }
        }
        return "en"
    }

    static let supportedCodes: Set<String> = Set(all.map(\.code))

    /// All 52 languages shipped in Localizable.xcstrings.
    static let all: [AppLanguage] = [
        AppLanguage(code: "en",      nativeName: "English (US)",           englishName: "English (United States)",  flag: "🇺🇸", isRTL: false),
        AppLanguage(code: "en-GB",   nativeName: "English (UK)",           englishName: "English (United Kingdom)", flag: "🇬🇧", isRTL: false),
        AppLanguage(code: "en-CA",   nativeName: "English (Canada)",       englishName: "English (Canada)",         flag: "🇨🇦", isRTL: false),
        AppLanguage(code: "en-AU",   nativeName: "English (Australia)",    englishName: "English (Australia)",      flag: "🇦🇺", isRTL: false),
        AppLanguage(code: "es",      nativeName: "Español (España)",       englishName: "Spanish (Spain)",          flag: "🇪🇸", isRTL: false),
        AppLanguage(code: "es-419",  nativeName: "Español (Latinoamérica)", englishName: "Spanish (Latin America)", flag: "🇲🇽", isRTL: false),
        AppLanguage(code: "fr",      nativeName: "Français",               englishName: "French",                   flag: "🇫🇷", isRTL: false),
        AppLanguage(code: "fr-CA",   nativeName: "Français (Canada)",      englishName: "French (Canada)",          flag: "🇨🇦", isRTL: false),
        AppLanguage(code: "de",      nativeName: "Deutsch",                englishName: "German",                   flag: "🇩🇪", isRTL: false),
        AppLanguage(code: "it",      nativeName: "Italiano",               englishName: "Italian",                  flag: "🇮🇹", isRTL: false),
        AppLanguage(code: "pt-BR",   nativeName: "Português (Brasil)",     englishName: "Portuguese (Brazil)",      flag: "🇧🇷", isRTL: false),
        AppLanguage(code: "pt-PT",   nativeName: "Português (Portugal)",   englishName: "Portuguese (Portugal)",    flag: "🇵🇹", isRTL: false),
        AppLanguage(code: "nl",      nativeName: "Nederlands",             englishName: "Dutch",                    flag: "🇳🇱", isRTL: false),
        AppLanguage(code: "ja",      nativeName: "日本語",                  englishName: "Japanese",                 flag: "🇯🇵", isRTL: false),
        AppLanguage(code: "ko",      nativeName: "한국어",                  englishName: "Korean",                   flag: "🇰🇷", isRTL: false),
        AppLanguage(code: "zh-Hans", nativeName: "简体中文",                englishName: "Chinese (Simplified)",     flag: "🇨🇳", isRTL: false),
        AppLanguage(code: "zh-Hant", nativeName: "繁體中文",                englishName: "Chinese (Traditional)",    flag: "🇹🇼", isRTL: false),
        AppLanguage(code: "hi",      nativeName: "हिन्दी",                  englishName: "Hindi",                    flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "pa",      nativeName: "ਪੰਜਾਬੀ",                 englishName: "Punjabi",                  flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "ar",      nativeName: "العربية",                englishName: "Arabic",                   flag: "🇸🇦", isRTL: true),
        AppLanguage(code: "tr",      nativeName: "Türkçe",                 englishName: "Turkish",                  flag: "🇹🇷", isRTL: false),
        AppLanguage(code: "pl",      nativeName: "Polski",                 englishName: "Polish",                   flag: "🇵🇱", isRTL: false),
        AppLanguage(code: "sv",      nativeName: "Svenska",                englishName: "Swedish",                  flag: "🇸🇪", isRTL: false),
        AppLanguage(code: "da",      nativeName: "Dansk",                  englishName: "Danish",                   flag: "🇩🇰", isRTL: false),
        AppLanguage(code: "nb",      nativeName: "Norsk Bokmål",           englishName: "Norwegian",                flag: "🇳🇴", isRTL: false),
        AppLanguage(code: "fi",      nativeName: "Suomi",                  englishName: "Finnish",                  flag: "🇫🇮", isRTL: false),
        AppLanguage(code: "el",      nativeName: "Ελληνικά",               englishName: "Greek",                    flag: "🇬🇷", isRTL: false),
        AppLanguage(code: "cs",      nativeName: "Čeština",                englishName: "Czech",                    flag: "🇨🇿", isRTL: false),
        AppLanguage(code: "hu",      nativeName: "Magyar",                 englishName: "Hungarian",                flag: "🇭🇺", isRTL: false),
        AppLanguage(code: "ro",      nativeName: "Română",                 englishName: "Romanian",                 flag: "🇷🇴", isRTL: false),
        AppLanguage(code: "uk",      nativeName: "Українська",             englishName: "Ukrainian",                flag: "🇺🇦", isRTL: false),
        AppLanguage(code: "ru",      nativeName: "Русский",                englishName: "Russian",                  flag: "🇷🇺", isRTL: false),
        AppLanguage(code: "he",      nativeName: "עברית",                  englishName: "Hebrew",                   flag: "🇮🇱", isRTL: true),
        AppLanguage(code: "th",      nativeName: "ไทย",                    englishName: "Thai",                     flag: "🇹🇭", isRTL: false),
        AppLanguage(code: "vi",      nativeName: "Tiếng Việt",             englishName: "Vietnamese",               flag: "🇻🇳", isRTL: false),
        AppLanguage(code: "id",      nativeName: "Bahasa Indonesia",       englishName: "Indonesian",               flag: "🇮🇩", isRTL: false),
        AppLanguage(code: "ms",      nativeName: "Bahasa Melayu",          englishName: "Malay",                    flag: "🇲🇾", isRTL: false),
        AppLanguage(code: "ca",      nativeName: "Català",                 englishName: "Catalan",                  flag: "🇪🇸", isRTL: false),
        AppLanguage(code: "hr",      nativeName: "Hrvatski",               englishName: "Croatian",                 flag: "🇭🇷", isRTL: false),
        AppLanguage(code: "sk",      nativeName: "Slovenčina",             englishName: "Slovak",                   flag: "🇸🇰", isRTL: false),
        AppLanguage(code: "sl",      nativeName: "Slovenščina",            englishName: "Slovenian",                flag: "🇸🇮", isRTL: false),
        AppLanguage(code: "lt",      nativeName: "Lietuvių",               englishName: "Lithuanian",               flag: "🇱🇹", isRTL: false),
        AppLanguage(code: "kk",      nativeName: "Қазақ тілі",             englishName: "Kazakh",                   flag: "🇰🇿", isRTL: false),
        AppLanguage(code: "bn",      nativeName: "বাংলা",                  englishName: "Bengali",                  flag: "🇧🇩", isRTL: false),
        AppLanguage(code: "gu",      nativeName: "ગુજરાતી",                englishName: "Gujarati",                 flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "kn",      nativeName: "ಕನ್ನಡ",                  englishName: "Kannada",                  flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "ml",      nativeName: "മലയാളം",                 englishName: "Malayalam",                flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "mr",      nativeName: "मराठी",                  englishName: "Marathi",                  flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "or",      nativeName: "ଓଡ଼ିଆ",                  englishName: "Odia",                     flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "ta",      nativeName: "தமிழ்",                  englishName: "Tamil",                    flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "te",      nativeName: "తెలుగు",                 englishName: "Telugu",                   flag: "🇮🇳", isRTL: false),
        AppLanguage(code: "ur",      nativeName: "اردو",                   englishName: "Urdu",                     flag: "🇵🇰", isRTL: true),
    ]
}
