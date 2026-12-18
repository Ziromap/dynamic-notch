import AppKit
import IslaCore
import QuickLookThumbnailing

enum DropZone: Equatable { case shelf, airdrop }

/// Files dragged onto the island: kept on the shelf (remembered across launches) or sent by AirDrop.
@MainActor @Observable
final class ShelfModel {
    private(set) var shelf = Shelf()
    private(set) var thumbnails: [URL: NSImage] = [:]

    private static let key = "shelfPaths"

    init() {
        let paths = UserDefaults.standard.stringArray(forKey: Self.key) ?? []
        // No pruning here: at login, external and network drives often aren't mounted yet.
        shelf.add(paths.map { URL(fileURLWithPath: $0) })
        loadThumbnails()
    }

    func add(_ urls: [URL]) {
        shelf.add(urls)
        save()
        loadThumbnails()
    }

    func remove(_ url: URL) { shelf.remove(url); save() }
    func clear() { shelf.clear(); save() }


    @ObservationIgnored private let airDropReturn = AirDropReturn()

    /// Opens the system AirDrop picker for these files.
    func airDrop(_ urls: [URL]) {
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        // The picker belongs to the active app, so Isla steps forward and hands focus back when it closes.
        airDropReturn.previous = NSWorkspace.shared.frontmostApplication
        service.delegate = airDropReturn
        NSApp.activate()
        service.perform(withItems: urls)
    }

    /// Forgets files that were deleted. Off the main thread (a stalled network drive can't freeze the island),
    /// and never files on a drive that isn't connected right now: they come back when it is.
    func prune() {
        let items = shelf.items
        Task {
            let gone = await Task.detached(priority: .utility) {
                Set(items.filter { Shelf.isGone($0) })
            }.value
            guard !gone.isEmpty else { return }
            shelf.removeAll(gone)
            save()
        }
    }

    private func save() {
        UserDefaults.standard.set(shelf.items.map(\.path), forKey: Self.key)
        thumbnails = thumbnails.filter { shelf.items.contains($0.key) }
    }

    /// Quick Look previews (photo, PDF page…), falling back to the file's icon; generated off the main thread.
    private func loadThumbnails() {
        for url in shelf.items where thumbnails[url] == nil {
            thumbnails[url] = NSWorkspace.shared.icon(forFile: url.path)
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 96, height: 96),
                                                       scale: 2, representationTypes: .thumbnail)
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { @Sendable [weak self] thumb, _ in
                guard let image = thumb?.cgImage else { return }
                DispatchQueue.main.async {
                    guard let self, self.shelf.items.contains(url) else { return }
                    self.thumbnails[url] = NSImage(cgImage: image, size: .zero)
                }
            }
        }
    }
}

/// Returns focus to the app you were using once the AirDrop picker finishes or is cancelled.
@MainActor
private final class AirDropReturn: NSObject, NSSharingServiceDelegate {
    var previous: NSRunningApplication?

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) { giveBack() }
    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
        giveBack()
    }

    private func giveBack() {
        guard let previous, previous != NSRunningApplication.current else { return NSApp.deactivate() }
        NSApp.yieldActivation(to: previous)
        previous.activate()
    }
}
