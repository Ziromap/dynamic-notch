import Testing
import IslaCore

@Test func languageFollowsTheMacWithEnglishAsFallback() {
    #expect(AppLanguage.pick(preferred: ["es-MX", "en-US"]) == .spanish)
    #expect(AppLanguage.pick(preferred: ["en-GB", "es-ES"]) == .english)
    #expect(AppLanguage.pick(preferred: ["fr-FR", "es-ES"]) == .spanish)
    #expect(AppLanguage.pick(preferred: ["fr-FR", "de-DE"]) == .english)
    #expect(AppLanguage.pick(preferred: []) == .english)
}
