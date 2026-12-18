import Foundation
import IslaCore

/// The language Isla shows, picked once at launch from the Mac's preferred languages.
let appLanguage = AppLanguage.pick(preferred: Locale.preferredLanguages)

/// A user-facing text in both languages, side by side so a translation can't drift from its source.
/// shortcut: two languages inline; move to a String Catalog if a third language is ever added.
func tr(_ spanish: String, _ english: String) -> String {
    appLanguage == .spanish ? spanish : english
}
