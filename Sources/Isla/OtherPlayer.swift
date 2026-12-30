import AppKit
import CoreAudio
import SwiftUI

/// The keyboard's ⏮ ⏯ ⏭ keys: macOS hands them to whatever app is playing. Needs Accessibility permission.
enum MediaKey {
    @MainActor static func press(_ command: MediaMonitor.Command) {
        let key = switch command { case .playpause: 16; case .next: 17; case .previous: 18 } // NX_KEYTYPE_PLAY, NEXT, PREVIOUS
        for state in [0xA, 0xB] { // down, up
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state) << 8), timestamp: 0,
                               windowNumber: 0, context: nil, subtype: 8, data1: key << 16 | state << 8, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

/// Any other app that's playing sound (a browser, TIDAL, Podcasts…). macOS doesn't tell apps what it plays, only
/// that it does, so there's no title or cover: its name and the media keys. Looked at only while Música is open.
@MainActor @Observable
final class OtherPlayer {
    struct App: Equatable { var pid: pid_t; var bundle: String?; var name: String; var icon: NSImage? }

    private(set) var app: App?
    private(set) var isPlaying = false
    /// A button was pressed without Accessibility permission.
    private(set) var needsPermission = false
    @ObservationIgnored private var isDemo = false
    /// Who was heard last and how many looks in a row: a notification's sound isn't a player.
    @ObservationIgnored private var heard: (pid: pid_t, times: Int) = (0, 0)
    /// Paused with the button here: it stays, to resume it, even with another player waiting.
    @ObservationIgnored private var pausedHere = false

    /// `known`: the player already followed by name (paused; it may drain its sound for a moment). It has the tab
    /// unless something else is really playing.
    func refresh(except known: String?) {
        guard !isDemo else { return }
        if PasteKey.allowed { needsPermission = false }
        if let known, app?.bundle == known { forget() }
        if let found = Self.playing(except: known) {
            heard = (found.pid, heard.pid == found.pid ? heard.times + 1 : 1)
            guard heard.times >= 3 || app?.pid == found.pid else { return }
            if !isPlaying || app?.pid != found.pid { app = found; isPlaying = true; pausedHere = false }
        } else {
            heard = (0, 0)
            guard let app else { return }
            isPlaying = false // its controls stay, to resume it
            if known != nil && !pausedHere || NSRunningApplication(processIdentifier: app.pid)?.isTerminated ?? true { forget() }
        }
    }

    func forget() {
        guard !isDemo, app != nil else { return }
        app = nil; isPlaying = false; pausedHere = false; heard = (0, 0)
    }

    func send(_ command: MediaMonitor.Command) {
        guard !isDemo else { isPlaying.toggle(); return }
        guard PasteKey.allowed else { needsPermission = true; return PasteKey.ask() }
        if command == .playpause { pausedHere = isPlaying }
        MediaKey.press(command)
    }

    func open() { if let app, !isDemo { NSRunningApplication(processIdentifier: app.pid)?.activate() } }

    /// QA: a made-up app.
    func demo() {
        isDemo = true
        isPlaying = true
        app = App(pid: 0, name: tr("Navegador", "Browser"), icon: NSImage(systemSymbolName: "globe", accessibilityDescription: nil))
    }

    // MARK: CoreAudio (public, no permission)

    private static func playing(except known: String?) -> App? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return nil }
        for id in ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size)
        where number(id, kAudioProcessPropertyIsRunningOutput) == 1 && number(id, kAudioProcessPropertyIsRunningInput) != 1 { // not a call
            guard let pid = number(id, kAudioProcessPropertyPID).map(pid_t.init(bitPattern:)), pid != getpid(),
                  let owner = owner(of: pid, bundle: bundle(id)), owner.bundleIdentifier != known else { continue }
            return App(pid: owner.processIdentifier, bundle: owner.bundleIdentifier, name: owner.localizedName ?? "", icon: owner.icon)
        }
        return nil
    }

    /// The app with a window behind a sound: browsers play from a helper ("com.google.Chrome.helper"; Safari's is WebKit's).
    private static func owner(of pid: pid_t, bundle: String?) -> NSRunningApplication? {
        if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular { return app }
        guard var bundle else { return nil }
        if bundle.hasPrefix("com.apple.WebKit") { bundle = "com.apple.Safari" }
        return NSWorkspace.shared.runningApplications
            .filter { app in app.activationPolicy == .regular && app.bundleIdentifier.map { bundle == $0 || bundle.hasPrefix($0 + ".") } == true }
            .max { $0.bundleIdentifier!.count < $1.bundleIdentifier!.count }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func number(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = address(selector), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func bundle(_ id: AudioObjectID) -> String? {
        var address = address(kAudioProcessPropertyBundleID), size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}

/// Música's player for an app that can't say what it's playing.
struct OtherPlayerView: View {
    let other: OtherPlayer
    let app: OtherPlayer.App
    let volume: SystemVolume

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button { other.open() } label: {
                    HStack(spacing: 12) {
                        if let icon = app.icon {
                            Image(nsImage: icon).renderingMode(icon.isTemplate ? .template : .original).resizable().scaledToFit()
                                .foregroundStyle(.white.opacity(0.7)).frame(width: 40, height: 40).accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                            Text(other.isPlaying ? tr("Sonando ahora", "Playing now") : tr("En pausa", "Paused"))
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                        }
                        .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .help(tr("Abrir \(app.name)", "Open \(app.name)"))
                Spacer(minLength: 8)
                HStack(spacing: 2) {
                    MediaButton(symbol: "backward.fill", label: tr("Anterior", "Previous")) { other.send(.previous) }
                    MediaButton(symbol: other.isPlaying ? "pause.fill" : "play.fill",
                                label: other.isPlaying ? tr("Pausar", "Pause") : tr("Reproducir", "Play"), size: 20) { other.send(.playpause) }
                    MediaButton(symbol: "forward.fill", label: tr("Siguiente", "Next")) { other.send(.next) }
                }
            }
            if let level = volume.level { HStack { Spacer(); VolumeControl(level: level) { volume.set($0) } } }
            if other.needsPermission {
                Button { CalendarMonitor.openPrivacySettings("Privacy_Accessibility") } label: {
                    Text(tr("Para controlar \(app.name), activa Dynamic Notch en Ajustes › Privacidad y seguridad › Accesibilidad",
                            "To control \(app.name), turn on Dynamic Notch in System Settings › Privacy & Security › Accessibility"))
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(PressScale())
            }
        }
    }
}
