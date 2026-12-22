/// A language the interface is written in.
public enum AppLanguage: CaseIterable, Sendable {
    case japanese
    case english

    init?(languageTag: String) {
        // The primary subtag, not a prefix: "jam" is Jamaican Creole.
        switch languageTag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first?.lowercased() {
        case "ja": self = .japanese
        case "en": self = .english
        default: return nil
        }
    }
}

/// Which language the user asked for. `system` follows macOS.
public enum LanguagePreference: String, CaseIterable, Sendable {
    case system
    case japanese = "ja"
    case english = "en"

    /// - Parameter preferredLanguages: the user's languages in order, as
    ///   `Locale.preferredLanguages` gives them. English when none is supported.
    public func resolved(preferredLanguages: [String]) -> AppLanguage {
        switch self {
        case .japanese: .japanese
        case .english: .english
        case .system: preferredLanguages.lazy.compactMap(AppLanguage.init(languageTag:)).first ?? .english
        }
    }
}
