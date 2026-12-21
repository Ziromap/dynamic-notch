import AppKit
import AVFoundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import IslaCore
import QuickLookThumbnailing

enum DropZone: Equatable { case shelf, airdrop }

/// Files dragged onto the island: kept on the shelf (remembered across launches) or sent by AirDrop.
@MainActor @Observable
final class ShelfModel {
    private(set) var shelf = Shelf()
    private(set) var thumbnails: [URL: NSImage] = [:]
    /// Files being converted, shown with a spinner on their tile.
    var converting: Set<URL> = []
    /// Output names taken by conversions still running, so two at once never pick the same one.
    @ObservationIgnored var reserved: Set<URL> = []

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

    func remove(_ url: URL) {
        shelf.remove(url); save()
        // A converted copy only lived on the Shelf: off it, it goes to the Trash (recoverable), not left hidden.
        if url.deletingLastPathComponent().standardizedFileURL == Self.conversions.standardizedFileURL {
            try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    }
    func clear() {
        let items = shelf.items
        shelf.clear(); save()
        for url in items where url.deletingLastPathComponent().standardizedFileURL == Self.conversions.standardizedFileURL {
            try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    }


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

// MARK: Converting


extension ShelfModel {
    /// Makes a copy of `url` in another format, beside it (or in Downloads if that folder can't be written),
    /// and shelves it. The original stays as it is; the copy never replaces another file.
    /// Converted copies live in the app's own folder: writing beside the original could need a privacy
    /// prompt (Desktop, Documents) and would leave files you didn't ask for around. Drag them out from the Shelf.
    static let conversions = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Dynamic Notch/Conversions", directoryHint: .isDirectory)

    /// Makes a copy of `url` in another format and shelves it. The original stays as it is, and the copy never
    /// replaces another file: names in use or being written are skipped.
    func convert(_ url: URL, to ext: String) {
        guard !converting.contains(url) else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.conversions, withIntermediateDirectories: true)
        let out = FileConversion.output(for: url, as: ext, in: Self.conversions) {
            fm.fileExists(atPath: $0.path) || reserved.contains($0)
        }
        converting.insert(url)
        reserved.insert(out)
        Task {
            let done: Bool
            if FileConversion.images.contains(url.pathExtension.lowercased()) {
                done = await Task.detached(priority: .userInitiated) { Self.image(url, to: out, as: ext) }.value
            } else {
                done = await Self.media(url, to: out, as: ext)
            }
            if !done { try? fm.removeItem(at: out) } // nothing half-written left behind
            converting.remove(url)
            reserved.remove(out)
            if done { add([out]) } else { NSSound.beep() }
        }
    }

    // shortcut: JPEG and HEIC have no transparency, so a see-through PNG comes out on black; flatten on white if asked.
    nonisolated private static func image(_ url: URL, to out: URL, as ext: String) -> Bool {
        if ext == "pdf" {
            guard let image = NSImage(contentsOf: url), let page = PDFPage(image: image) else { return false }
            let document = PDFDocument()
            document.insert(page, at: 0)
            return document.write(to: out)
        }
        let type: UTType = ext == "png" ? .png : ext == "heic" ? .heic : .jpeg
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let destination = CGImageDestinationCreateWithURL(out as CFURL, type.identifier as CFString, 1, nil) else { return false }
        // From the source, so orientation and colour profile carry over.
        CGImageDestinationAddImageFromSource(destination, source, 0,
                                             [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }

    private static func media(_ url: URL, to out: URL, as ext: String) async -> Bool {
        let audioOnly = ext == "m4a"
        guard let session = AVAssetExportSession(asset: AVURLAsset(url: url),
                                                 presetName: audioOnly ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality)
        else { return false }
        do {
            try await session.export(to: out, as: audioOnly ? .m4a : .mp4)
            return true
        } catch {
            return false
        }
    }
}
