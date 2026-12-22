import AppKit
import ApplicationServices
import IslaCore

/// Where the clipboard outlives the app: what you pinned and, only if you ask for it, the whole history.
/// Readable by your user only.
enum ClipboardFile {
    /// The bare binary (QA, swift run) never touches yours: nothing is saved unless ISLA_CLIPBOARD_FILE says where.
    private static let url: URL? = Bundle.main.bundleIdentifier == nil
        ? QA.env["ISLA_CLIPBOARD_FILE"].map { URL(fileURLWithPath: $0) }
        : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Dynamic Notch", isDirectory: true).appendingPathComponent("clipboard.plist")
    /// One at a time and in order, off the main thread: images can make it several MB.
    private static let queue = DispatchQueue(label: "local.isla.clipboard", qos: .utility)

    static func load() -> [ClipItem] {
        if let url { try? FileManager.default.removeItem(at: url.appendingPathExtension("new")) } // never finished
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return [] }
        if let data = try? Data(contentsOf: url), let items = try? PropertyListDecoder().decode([ClipItem].self, from: data) { return items }
        // Unreadable (damaged, or from a newer version): set aside, or the next save would wipe your pins for good.
        let aside = url.appendingPathExtension("bad")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: url, to: aside)
        return []
    }

    /// The damaged file set aside, or one a crash left half saved: they may hold history you asked to forget.
    static func forgetLeftovers() {
        guard let url else { return }
        queue.async { for ext in ["bad", "new"] { try? FileManager.default.removeItem(at: url.appendingPathExtension(ext)) } }
    }

    /// Quitting: what was saved has to be on disk before the app goes.
    static func flush() { queue.sync {} }

    /// shortcut: the whole file each time (32 MB of images at most); one file per image if that's ever felt.
    static func save(_ items: [ClipItem], failed: @escaping @MainActor @Sendable () -> Void) {
        guard let url else { return }
        queue.async {
            let files = FileManager.default
            do {
                guard !items.isEmpty else {
                    if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
                    return
                }
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                let data = try encoder.encode(items)
                try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                // Written beside it, private from the start, then swapped in whole.
                let new = url.appendingPathExtension("new")
                try? files.removeItem(at: new)
                guard files.createFile(atPath: new.path, contents: data, attributes: [.posixPermissions: 0o600]),
                      rename(new.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
            } catch {
                Task { @MainActor in failed() }
            }
        }
    }
}

/// Types ⌘V in the app in front. Needs Accessibility permission.
enum PasteKey {
    static var allowed: Bool { AXIsProcessTrusted() }

    /// Shows macOS's own prompt if it isn't allowed yet.
    static func ask() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }

    static func press() {
        let source = CGEventSource(stateID: .privateState) // whatever keys you're still holding don't join in
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: down) else { return }
            event.flags = .maskCommand
            event.keyboardSetUnicodeString(stringLength: 1, unicodeString: [UniChar(118)]) // "v" on any keyboard layout
            event.post(tap: .cgSessionEventTap)
        }
    }
}
