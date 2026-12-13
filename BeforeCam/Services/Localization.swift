import Foundation

/// Looks up a catalog key in the app's currently selected language.
func L(_ key: String) -> String {
    let saved = UserDefaults.standard.string(forKey: "appLanguageCode") ?? ""
    if !saved.isEmpty {
        let locale = Locale(identifier: saved)
        let localized = String(localized: String.LocalizationValue(key), table: nil, bundle: .main, locale: locale, comment: "")
        if localized != key {
            return localized
        }
        // Fallback through exact .lproj bundle if String(localized:locale:) fell back
        let candidates = [
            saved,
            saved.replacingOccurrences(of: "-", with: "_"),
            saved.split(separator: "-").first.map(String.init) ?? saved
        ]
        for candidate in candidates {
            if let path = Bundle.main.path(forResource: candidate, ofType: "lproj"),
               let bundle = Bundle(path: path) {
                let value = bundle.localizedString(forKey: key, value: nil, table: nil)
                if value != key { return value }
            }
        }
    }
    return String(localized: String.LocalizationValue(key))
}

/// Active locale reflecting the user's in-app language pick (or system default).
var activeAppLocale: Locale {
    let saved = UserDefaults.standard.string(forKey: "appLanguageCode") ?? ""
    return saved.isEmpty ? .current : Locale(identifier: saved)
}

/// "3 of 5 rooms captured" in the current language.
func progressText(captured: Int, total: Int) -> String {
    String(format: L("checklist.progress"), locale: activeAppLocale, captured, total)
}

enum Formatters {
    /// "9 days" / "1 day" in the app language, with the system's own plural rules.
    static func days(_ count: Int) -> String {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = activeAppLocale
        formatter.calendar = calendar
        formatter.allowedUnits = [.day]
        formatter.unitsStyle = .full
        return formatter.string(from: DateComponents(day: count)) ?? "\(count)"
    }

    /// Whole number in the app language's digits and grouping.
    static func count(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = activeAppLocale
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static var dateTime: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = activeAppLocale
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }

    static var date: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = activeAppLocale
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }

    static func dateRange(_ start: Date, _ end: Date) -> String {
        let formatter = DateIntervalFormatter()
        formatter.locale = activeAppLocale
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: start, to: end)
    }

    /// Evidence values are language-neutral: decimal point and ISO 8601.
    static func coordinate(_ lat: Double, _ lon: Double) -> String {
        String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), lat, lon)
    }

    static func coordinateDMS(_ lat: Double, _ lon: Double) -> String {
        let latDir = lat >= 0 ? "N" : "S"
        let lonDir = lon >= 0 ? "E" : "W"
        return String(format: "%.5f° %@, %.5f° %@", locale: Locale(identifier: "en_US_POSIX"), abs(lat), latDir, abs(lon), lonDir)
    }

    static func heading(_ degrees: Double) -> String {
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((degrees / 45).rounded()) % 8
        return String(format: "%.0f° %@", locale: Locale(identifier: "en_US_POSIX"), degrees, names[index])
    }

    static func stamp(_ date: Date, timeZoneID: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss zzz"
        return formatter.string(from: date)
    }

    static func hudStamp(_ date: Date, timeZoneID: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        formatter.dateFormat = "dd MMM yyyy · HH:mm:ss zzz"
        return formatter.string(from: date).uppercased()
    }
}
