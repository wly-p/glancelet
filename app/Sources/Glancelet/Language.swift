import Foundation

/// The app's own language, which can differ from the one macOS uses.
enum Language: String, CaseIterable, Identifiable {
    case system = "", english = "en", chinese = "zh-Hant"

    var id: Self { self }

    static var chosen: Language {
        get { Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .system }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "language")
            // For the few texts macOS supplies, from the next launch on.
            if newValue == .system { UserDefaults.standard.removeObject(forKey: "AppleLanguages") } else { UserDefaults.standard.set([newValue.rawValue], forKey: "AppleLanguages") }
        }
    }

    /// Chosen by the user, or else the best match for the languages set in macOS.
    var code: String {
        guard self == .system else { return rawValue }
        let wanted = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String] ?? []
        return Bundle.preferredLocalizations(from: ["en", "zh-Hant"], forPreferences: wanted).first ?? "en"
    }

    var locale: Locale { Locale(identifier: code) }
}

/// Looks a text up in the app's own language.
func tr(_ key: String.LocalizationValue) -> String {
    let bundle = Bundle.main.path(forResource: Language.chosen.code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    return String(localized: key, bundle: bundle, locale: Language.chosen.locale)
}
