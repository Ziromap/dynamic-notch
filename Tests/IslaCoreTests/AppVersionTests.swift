import Testing
@testable import IslaCore

@Test func newerComparesNumbersNotText() {
    #expect(AppVersion.isNewer("v0.17", than: "0.16"))
    #expect(AppVersion.isNewer("0.16.1", than: "0.16"))
    #expect(AppVersion.isNewer("1.0", than: "0.99"))
    #expect(AppVersion.isNewer("0.100", than: "0.99"))
}

@Test func sameOrOlderIsNotNewer() {
    #expect(!AppVersion.isNewer("v0.16", than: "0.16"))
    #expect(!AppVersion.isNewer("0.16.0", than: "0.16"))
    #expect(!AppVersion.isNewer("0.15", than: "0.16"))
}

@Test func nonVersionsAreNeverNewer() {
    #expect(!AppVersion.isNewer("v0.17", than: "dev"))
    #expect(!AppVersion.isNewer("beta", than: "0.16"))
    #expect(!AppVersion.isNewer("", than: "0.16"))
    #expect(AppVersion.clean("v0.17") == "0.17")
}
