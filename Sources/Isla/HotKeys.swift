import AppKit
import Carbon.HIToolbox

/// System-wide shortcuts (⌃⌥ + key). Carbon hot keys need no Accessibility permission and only
/// wake the app when pressed.
@MainActor
final class HotKeys {
    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var handler: EventHandlerRef?

    /// Replaces every shortcut with these (key code → action); an empty list turns them all off.
    func set(_ shortcuts: [(key: Int, action: () -> Void)]) {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        actions = [:]
        guard !shortcuts.isEmpty else { return }
        installHandler()
        for (index, shortcut) in shortcuts.enumerated() {
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(shortcut.key), UInt32(controlKey | optionKey),
                                             EventHotKeyID(signature: 0x4953_4C41 /* "ISLA" */, id: id),
                                             GetApplicationEventTarget(), 0, &ref)
            // Taken by another app: that shortcut stays theirs, the rest still work.
            guard status == noErr, let ref else { continue }
            refs.append(ref)
            actions[id] = shortcut.action
        }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard let context else { return noErr }
            let hotKeys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { hotKeys.actions[key.id]?() } // Carbon delivers on the main thread
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Files selected in the Finder window in front, or [] when Finder isn't in front or nothing is selected.
    /// Asks once for permission to talk to Finder (Automation). Runs off the main thread: a busy Finder
    /// (or the permission dialog) would otherwise freeze the island.
    static func finderSelection() async -> [URL] {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return [] }
        return await Task.detached(priority: .userInitiated) { runFinderSelection() }.value
    }

    private nonisolated static func runFinderSelection() -> [URL] {
        let source = """
        tell application "Finder"
            set paths to {}
            repeat with item_ in (selection as alias list)
                set end of paths to POSIX path of item_
            end repeat
            return paths
        end tell
        """
        guard let list = NSAppleScript(source: source)?.executeAndReturnError(nil), list.numberOfItems > 0 else { return [] }
        return (1...list.numberOfItems).compactMap { list.atIndex($0)?.stringValue }.map { URL(fileURLWithPath: $0) }
    }
}
