import AudioToolbox
import CoreAudio

/// The Mac's output volume (speakers, AirPods…), read and set through CoreAudio: no permission needed.
/// Follows changes made elsewhere (keyboard keys, Control Center) and switches of output device.
@MainActor @Observable
final class SystemVolume {
    /// 0…1, or nil when the current output has no volume control (e.g. some HDMI displays). 0 while muted.
    private(set) var level: Float?
    /// Called when the volume or mute changes on the device itself (keys, Control Center, the island's slider).
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var muted = false
    /// Changes right after a device switch (AirPods syncing their volume) or our own slider aren't news.
    @ObservationIgnored private var quietUntil = Date.distantPast
    private func changed() { if Date() > quietUntil { onChange?() } }

    @ObservationIgnored private var device = AudioObjectID(kAudioObjectUnknown)
    @ObservationIgnored private var volumeListener: AudioObjectPropertyListenerBlock?
    @ObservationIgnored private var muteListener: AudioObjectPropertyListenerBlock?

    private static var defaultOutput = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    private static var volume = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private static var mute = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)

    func start() {
        var address = Self.defaultOutput
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.bind() }
        }
        bind()
    }

    func set(_ value: Float) {
        quietUntil = Date().addingTimeInterval(1)
        var volume = max(0, min(1, value))
        // Like the system slider: raising the volume of a muted output unmutes it.
        if muted, volume > 0 {
            var off: UInt32 = 0
            var muteAddress = Self.mute
            AudioObjectSetPropertyData(device, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off)
        }
        var address = Self.volume
        guard AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume) == noErr
        else { return }
        level = volume
    }

    /// Watches the volume of whatever device is the output now.
    private func bind() {
        var address = Self.volume
        if device != kAudioObjectUnknown {
            if let volumeListener { AudioObjectRemovePropertyListenerBlock(device, &address, .main, volumeListener) }
            var muteAddress = Self.mute
            if let muteListener { AudioObjectRemovePropertyListenerBlock(device, &muteAddress, .main, muteListener) }
        }
        volumeListener = nil
        muteListener = nil
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var output = Self.defaultOutput
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &output, 0, nil, &size, &id)
        device = id
        quietUntil = Date().addingTimeInterval(1.5)
        var settable: DarwinBoolean = false
        guard id != kAudioObjectUnknown, AudioObjectIsPropertySettable(id, &address, &settable) == noErr,
              settable.boolValue else { level = nil; return }
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.read(); self?.changed() }
        }
        volumeListener = listener
        AudioObjectAddPropertyListenerBlock(id, &address, .main, listener)
        var muteAddress = Self.mute
        if AudioObjectHasProperty(id, &muteAddress) {
            let onMute: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.read(); self?.changed() }
            }
            muteListener = onMute
            AudioObjectAddPropertyListenerBlock(id, &muteAddress, .main, onMute)
        }
        read()
    }

    private func read() {
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = Self.volume
        var flag: UInt32 = 0
        var flagSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddress = Self.mute
        muted = AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &flagSize, &flag) == noErr && flag != 0
        level = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? (muted ? 0 : value) : nil
    }
}
