import Foundation
import Testing
@testable import IslaCore

private let t0 = Date(timeIntervalSinceReferenceDate: 1000)

@Test func stopwatchAccumulatesAcrossPauses() {
    var watch = Stopwatch()
    watch.start(at: t0)
    #expect(watch.elapsed(at: t0 + 5) == 5)
    watch.pause(at: t0 + 5)
    #expect(!watch.isRunning)
    #expect(watch.elapsed(at: t0 + 100) == 5)
    watch.start(at: t0 + 100)
    watch.start(at: t0 + 200) // a second start is ignored
    #expect(watch.elapsed(at: t0 + 102) == 7)
    watch.reset()
    #expect(watch == Stopwatch())
}

@Test func countdownRemainingAndProgress() {
    let timer = Countdown(duration: 60, from: t0)
    #expect(timer.remaining(at: t0 + 15) == 45)
    #expect(timer.progress(at: t0 + 15) == 0.25)
    #expect(timer.remaining(at: t0 + 90) == 0)
    #expect(timer.progress(at: t0 + 90) == 1)
}

@Test func clipboardDedupesAndCaps() {
    var history = ClipboardHistory(limit: 3)
    for text in ["a", "b", "c", "a", "  ", "d"] { history.add(.text(text)) }
    #expect(history.items.map(\.content) == [.text("d"), .text("a"), .text("c")])
}

@Test func clipboardKeepsIdWhenMovingToTop() {
    var history = ClipboardHistory()
    let first = history.add(.text("a"))
    history.add(.text("b"))
    #expect(history.add(.text("a"))?.id == first?.id)
}

@Test func clipboardDropsOldestImagesOverBudget() {
    var history = ClipboardHistory()
    let big = 7_000_000
    for i in 0..<6 { history.add(.image(Data(repeating: UInt8(i), count: big), type: "public.png")) }
    history.add(.text("hola"))
    #expect(history.imageBytes <= ClipboardHistory.maxTotalImageBytes)
    #expect(history.items.first?.content == .text("hola"))
    #expect(history.items.count == 5) // text + the 4 newest images
}

@Test func clipboardImages() {
    var history = ClipboardHistory()
    #expect(history.add(.image(Data([1, 2, 3]), type: "public.png")) != nil)
    #expect(history.add(.image(Data(), type: "public.png")) == nil)
    #expect(history.add(.image(Data(count: ClipboardHistory.maxImageBytes + 1), type: "public.png")) == nil)
}

@Test func durationFormats() {
    #expect(TimeFormat.duration(307) == "05:07")
    #expect(TimeFormat.duration(3723) == "1:02:03")
    #expect(TimeFormat.duration(307.42, hundredths: true, separator: ",") == "05:07,42")
    #expect(TimeFormat.duration(-3) == "00:00")
}

@Test func clipboardTruncatesHugeText() {
    var history = ClipboardHistory()
    history.add(.text(String(repeating: "x", count: ClipboardHistory.maxLength + 5_000)))
    #expect(history.items.first?.content == .text(String(repeating: "x", count: ClipboardHistory.maxLength)))
}

@Test func clipboardSkipsSecretsAndRemoteItems() {
    #expect(ClipboardHistory.shouldRecord(types: ["public.utf8-plain-text"]))
    #expect(!ClipboardHistory.shouldRecord(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
    #expect(!ClipboardHistory.shouldRecord(types: ["public.utf8-plain-text", "com.apple.is-remote-clipboard"]))
}

@Test func clipboardPinsOutliveTheLimitAndClearing() {
    var history = ClipboardHistory(limit: 2)
    let pin = history.add(.text("fijado"))!
    history.togglePin(pin.id)
    for text in ["a", "b", "c"] { history.add(.text(text)) }
    #expect(history.items.map(\.content) == [.text("c"), .text("b"), .text("fijado")])
    let again = history.add(.text("fijado"))
    #expect(again?.pinned == true) // copied again: moved up, still pinned
    history.clear()
    #expect(history.items.map(\.id) == [pin.id])
    history.togglePin(pin.id) // unpinned, it goes with the rest
    history.clear()
    #expect(history.items.isEmpty)
}

@Test func clipboardPinnedImagesLeaveRoomForNewOnes() {
    var history = ClipboardHistory()
    let images = (0..<3).map { history.add(.image(Data(repeating: UInt8($0), count: 7_000_000), type: "public.png"))! }
    history.togglePin(images[0].id)
    history.togglePin(images[1].id)
    let third = history.togglePin(images[2].id)
    #expect(!third)
    #expect(history.items.count(where: \.pinned) == 2)
}

@Test func clipboardSearch() {
    var history = ClipboardHistory()
    let old = history.add(.text("Reunión del lunes"))!
    history.add(.image(Data([1]), type: "public.png"))
    history.add(.text("reunion con Ana"))
    history.togglePin(old.id)
    #expect(history.search("REUNION", imageName: "Imagen").map(\.content) == [.text("Reunión del lunes"), .text("reunion con Ana")])
    #expect(history.search("imag", imageName: "Imagen").count == 1)
    #expect(history.search(" ", imageName: "Imagen").first?.id == old.id)
    #expect(history.search("nada", imageName: "Imagen").isEmpty)
}

@Test func clipboardSurvivesSaving() throws {
    var history = ClipboardHistory()
    history.add(.image(Data([1, 2]), type: "public.png"))
    let pin = history.add(.text("a"))!
    history.togglePin(pin.id)
    let saved = try PropertyListEncoder().encode(history.items)
    let restored = ClipboardHistory(restoring: try PropertyListDecoder().decode([ClipItem].self, from: saved))
    #expect(restored == history)
}
