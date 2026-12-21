import Foundation

/// Files you dropped on the island: references to them (nothing is copied), newest first.
public struct Shelf: Equatable, Sendable {
    public private(set) var items: [URL] = []
    public let limit: Int

    public init(limit: Int = 30) { self.limit = limit }

    /// Adds file URLs; a file already there moves to the front. Non-file URLs are ignored.
    public mutating func add(_ urls: [URL]) {
        let files = urls.filter(\.isFileURL).map(\.standardizedFileURL)
        var seen = Set<URL>()
        let fresh = files.reversed().filter { seen.insert($0).inserted }.reversed()
        items.removeAll { fresh.contains($0) }
        items.insert(contentsOf: fresh, at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
    }

    public mutating func remove(_ url: URL) { items.removeAll { $0 == url } }
    public mutating func clear() { items.removeAll() }

    public mutating func removeAll(_ urls: Set<URL>) { items.removeAll { urls.contains($0) } }

    /// ⇧-click: the files from `anchor` to `url`, both included, in shelf order (just `url` if either is gone).
    public func range(from anchor: URL, to url: URL) -> [URL] {
        guard let a = items.firstIndex(of: anchor), let b = items.firstIndex(of: url) else { return [url] }
        return Array(items[min(a, b)...max(a, b)])
    }

    /// True when the file was deleted or moved. A file on an external or network drive that isn't
    /// mounted right now is not gone: it comes back when the drive does.
    public static func isGone(_ url: URL, exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> Bool {
        let parts = url.standardizedFileURL.pathComponents // ["/", "Volumes", "Disk", ...]
        if parts.count > 2, parts[1] == "Volumes", !exists("/Volumes/" + parts[2]) { return false }
        return !exists(url.path)
    }
}
