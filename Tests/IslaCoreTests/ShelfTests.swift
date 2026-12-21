import Foundation
import Testing
@testable import IslaCore

@Test func shelfKeepsNewestFirstWithoutDuplicates() {
    var shelf = Shelf(limit: 3)
    let a = URL(fileURLWithPath: "/tmp/a.txt"), b = URL(fileURLWithPath: "/tmp/b.png")
    shelf.add([a, b])
    #expect(shelf.items == [a, b])
    shelf.add([URL(fileURLWithPath: "/tmp/./b.png"), URL(string: "https://example.com")!])
    #expect(shelf.items == [b, a]) // same file moves to the front; web links ignored
    shelf.add([URL(fileURLWithPath: "/tmp/c"), URL(fileURLWithPath: "/tmp/d")])
    #expect(shelf.items.count == 3 && shelf.items.first?.lastPathComponent == "c")
}

@Test func shelfForgetsMissingFiles() {
    var shelf = Shelf()
    let kept = URL(fileURLWithPath: "/tmp/kept"), gone = URL(fileURLWithPath: "/tmp/gone")
    shelf.add([kept, gone])
    shelf.removeAll(Set(shelf.items.filter { Shelf.isGone($0) { $0 == kept.path } }))
    #expect(shelf.items == [kept])
    shelf.remove(kept)
    #expect(shelf.items.isEmpty)
}

@Test func filesOnUnmountedDrivesAreNotGone() {
    let onDrive = URL(fileURLWithPath: "/Volumes/Backup/photo.jpg")
    #expect(!Shelf.isGone(onDrive) { _ in false }) // drive not mounted: keep it
    #expect(Shelf.isGone(onDrive) { $0 == "/Volumes/Backup" }) // drive mounted, file missing: gone
}

@Test func shiftClickRange() {
    var shelf = Shelf()
    let files = ["a", "b", "c", "d"].map { URL(fileURLWithPath: "/tmp/\($0)") }
    shelf.add(files) // kept in this order
    #expect(shelf.range(from: files[3], to: files[1]) == Array(files[1...3]))
    #expect(shelf.range(from: URL(fileURLWithPath: "/tmp/gone"), to: files[0]) == [files[0]])
}
