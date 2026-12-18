import AppKit
import ApplicationServices

/// Windows-style cut for files in Finder: ⌘X copies the selection and marks it as cut; the next ⌘V
/// in Finder becomes ⌘⌥V, Finder's own "move here". Needs Accessibility permission (an event tap).
/// Typing is left alone: ⌘X/⌘V in a text field (renaming, search) work as usual.
@MainActor @Observable
final class FinderCut {
    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var source: CFRunLoopSource?
    /// Pasteboard change count of a cut Finder really made (files on the pasteboard); nil when none is pending.
    @ObservationIgnored private var cutChangeCount: Int?
    @ObservationIgnored private var cutAt = Date.distantPast
    @ObservationIgnored private var confirmTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    /// The tap is installed (Accessibility allowed); Ajustes shows a note while it isn't.
    private(set) var isRunning = false

    /// `ask`: show macOS's Accessibility prompt if Isla isn't allowed yet (only when you switch it on).
    func setEnabled(_ on: Bool, ask: Bool = true) {
        retryTask?.cancel()
        guard on else { stop(); return }
        if AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": ask] as CFDictionary) { start(); return }
        // Waiting for you in System Settings › Privacy › Accessibility: check for two minutes, then give up.
        retryTask = Task { [weak self] in
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                if AXIsProcessTrusted() { self?.start(); return }
            }
        }
    }

    private func start() {
        guard tap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let cut = Unmanaged<FinderCut>.fromOpaque(context).takeUnretainedValue()
            // The letter typed, not the key's position, so ⌘X is ⌘X on any keyboard layout.
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
            let letter = String(utf16CodeUnits: chars, count: length).lowercased()
            let flags = event.flags.rawValue
            let repeating = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            // The tap's source runs on the main run loop.
            switch MainActor.assumeIsolated({ cut.decide(type.rawValue, flags: flags, letter: letter, repeating: repeating) }) {
            case .pass: break
            case .copy: // ⌘X → ⌘C: the key code and the text, since menus match on either
                event.setIntegerValueField(.keyboardEventKeycode, value: 8)
                event.keyboardSetUnicodeString(stringLength: 1, unicodeString: [UniChar(99)])
            case .move: event.flags.insert(.maskAlternate) // ⌘V → ⌘⌥V
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isRunning = true
    }

    private func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        cutChangeCount = nil
        isRunning = false
    }

    enum Action: Sendable { case pass, copy, move }

    private func decide(_ type: UInt32, flags raw: UInt64, letter: String, repeating: Bool) -> Action {
        // macOS turns a slow tap off; turn it back on instead of silently losing cut.
        if type == CGEventType.tapDisabledByTimeout.rawValue || type == CGEventType.tapDisabledByUserInput.rawValue {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return .pass
        }
        let flags = CGEventFlags(rawValue: raw).intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        guard flags == .maskCommand, letter == "x" || letter == "v", !repeating,
              Self.finderInFront, !Self.typing else { return .pass }
        if letter == "x" {
            let before = NSPasteboard.general.changeCount
            cutChangeCount = nil
            // Only a cut that Finder actually turned into files on the pasteboard counts. Nothing selected,
            // or the key going elsewhere, leaves the pasteboard alone and nothing is pending.
            confirmTask?.cancel()
            confirmTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, let self else { return }
                let board = NSPasteboard.general
                if board.changeCount == before + 1,
                   board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) {
                    self.cutChangeCount = board.changeCount
                    self.cutAt = .now
                }
            }
            return .copy
        }
        guard let count = cutChangeCount else { return .pass }
        cutChangeCount = nil
        // Paste normally if anything was copied since, or if the cut is old (shortcut: 10 min, then forgotten).
        guard NSPasteboard.general.changeCount == count, Date.now.timeIntervalSince(cutAt) < 600 else { return .pass }
        return .move
    }

    private static var finderInFront: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    }

    /// A text field has the keyboard (renaming a file, the search field, Go to Folder).
    /// Asks with a short timeout: a stuck Finder must never hold up the keyboard.
    private static var typing: Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.1)
        var focused: AnyObject?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.1)
        var role: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        return ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(role as? String ?? "")
    }
}
