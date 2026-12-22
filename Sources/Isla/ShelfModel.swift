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
    /// Files picked with a click, for the actions in the tab's top bar. Forgotten when the tab closes.
    var selected: Set<URL> = []
    /// Where a ⇧-click range starts: the last file clicked.
    @ObservationIgnored private var anchor: URL?
    /// The selection before the last click, for a click that turns out to be a double click.
    @ObservationIgnored private var beforeClick: (url: URL, selected: Set<URL>, anchor: URL?)?
    /// A conversion of several files: how many are done, of how many.
    private(set) var batch: (done: Int, total: Int)?
    /// Converting something: the island stays open to show it. `onIdle` says when that's over.
    var busy: Bool { batch != nil || !converting.isEmpty }
    @ObservationIgnored var onIdle: (() -> Void)?
    /// A short line in the top bar after a batch, such as files that were already in that format.
    private(set) var note: String?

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

    /// A click toggles a file; ⇧-click adds every file from the last one clicked.
    func click(_ url: URL, range: Bool) {
        beforeClick = (url, selected, anchor)
        if range, let anchor { selected.formUnion(shelf.range(from: anchor, to: url)) }
        else if selected.remove(url) == nil { selected.insert(url) }
        anchor = url
    }

    /// Undoes the last click if it was on `url`; files that left the Shelf since then stay out.
    func undoClick(_ url: URL) {
        guard let before = beforeClick, before.url == url else { return }
        selected = before.selected.intersection(shelf.items)
        anchor = before.anchor
        beforeClick = nil
    }

    func selectAll() { selected = Set(shelf.items) }

    /// The selection in shelf order.
    var selection: [URL] { shelf.items.filter(selected.contains) }

    func removeSelected() { selection.forEach(remove) }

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
        selected.formIntersection(shelf.items)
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
    func convert(_ url: URL, to ext: String) { Task { await convertNow(url, to: ext) } }

    /// Converts the selected files of one kind, one after another so a pile of videos doesn't swamp the Mac.
    /// Files already in that format are left alone and counted in the note.
    func convertSelected(_ kind: FileConversion.Kind, to ext: String) {
        guard batch == nil else { return }
        let ofKind = selection.filter { FileConversion.kind(of: $0.pathExtension) == kind }
        let files = ofKind.filter { FileConversion.targets(for: $0.pathExtension).contains(ext) && !converting.contains($0) }
        let skipped = ofKind.filter { !FileConversion.targets(for: $0.pathExtension).contains(ext) }.count
        guard !files.isEmpty else { return }
        batch = (0, files.count)
        Task {
            var failed = 0
            for file in files {
                if await !convertNow(file, to: ext, quiet: true) { failed += 1 }
                batch?.done += 1
            }
            batch = nil
            onIdle?()
            var parts: [String] = []
            if skipped > 0 { parts.append(tr("\(skipped) ya en \(ext.uppercased())", "\(skipped) already \(ext.uppercased())")) }
            if failed > 0 { parts.append(tr("\(failed) sin convertir", "\(failed) not converted")) }
            if !parts.isEmpty { show(parts.joined(separator: " · ")) }
        }
    }

    private func show(_ text: String) {
        note = text
        Task {
            try? await Task.sleep(for: .seconds(4))
            if note == text { note = nil }
        }
    }

    @discardableResult
    func convertNow(_ url: URL, to ext: String, quiet: Bool = false) async -> Bool {
        guard !converting.contains(url) else { return false }
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.conversions, withIntermediateDirectories: true)
        let out = FileConversion.output(for: url, as: ext, in: Self.conversions) {
            fm.fileExists(atPath: $0.path) || reserved.contains($0)
        }
        converting.insert(url)
        reserved.insert(out)
        let done: Bool
        if FileConversion.images.contains(url.pathExtension.lowercased()) {
            done = await Task.detached(priority: .userInitiated) { Self.image(url, to: out, as: ext) }.value
        } else {
            done = await Self.media(url, to: out, as: ext)
        }
        if !done { try? fm.removeItem(at: out) } // nothing half-written left behind
        converting.remove(url)
        reserved.remove(out)
        if done { add([out]) } else if !quiet { NSSound.beep() } // a batch says it in its note instead
        if !busy { onIdle?() }
        return done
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
