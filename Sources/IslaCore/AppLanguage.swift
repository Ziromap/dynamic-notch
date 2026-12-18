/// Isla speaks Spanish and English. It follows the Mac's language order (System Settings › General ›
/// Language & Region, or Isla's own language there): the first of the two that appears wins; a Mac in any
/// other language gets English, the secondary language.
public enum AppLanguage: Sendable {
    case spanish, english

    public static func pick(preferred: [String]) -> AppLanguage {
        for tag in preferred {
            let code = tag.lowercased().prefix(2)
            if code == "es" { return .spanish }
            if code == "en" { return .english }
        }
        return .english
    }
}
