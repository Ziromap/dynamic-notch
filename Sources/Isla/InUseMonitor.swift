import CoreAudio
import CoreMediaIO

/// Notices when any app starts using the camera or the microphone, like the dot on iPhone.
/// Public CoreAudio (per-app recording) and CoreMediaIO (camera running) flags: no permission, nothing recorded, no polling.
@MainActor
final class InUseMonitor {
    /// Called when the camera or the microphone turns on, with what is in use now.
    var onStart: ((_ camera: Bool, _ mic: Bool, _ cameraStarted: Bool) -> Void)?
    private var camera = false
    private var mic = false
    private var processes: [AudioObjectID] = []
    private var micListener: AudioObjectPropertyListenerBlock?
    private var cameras: [CMIOObjectID] = []
    private var cameraListener: CMIOObjectPropertyListenerBlock?

    private static var processList = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    /// Per app, not per device: a headset that also plays sound must not read as a microphone in use.
    private static var recording = AudioObjectPropertyAddress(
        mSelector: kAudioProcessPropertyIsRunningInput, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    private static var pid = AudioObjectPropertyAddress(
        mSelector: kAudioProcessPropertyPID, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    private static var devices = CMIOObjectPropertyAddress(
        mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
        mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
        mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    private static var cameraRunning = CMIOObjectPropertyAddress(
        mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
        mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
        mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))

    func start() {
        var address = Self.processList
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.bindMic() }
        }
        var list = Self.devices
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &list, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.bindCameras() }
        }
        bindMic()
        bindCameras()
        ready = true // what was already on at launch isn't news
    }
    private var ready = false

    /// Watches every app that has audio open; an app starting or quitting changes the list.
    private func bindMic() {
        var address = Self.recording
        if let micListener { for id in processes { AudioObjectRemovePropertyListenerBlock(id, &address, .main, micListener) } }
        var list = Self.processList
        var size: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &list, 0, nil, &size)
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &list, 0, nil, &size, &ids)
        let me = getpid()
        processes = ids.filter { id in // not us: nothing of ours records, but never count it if it did
            var pid: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            var address = Self.pid
            return AudioObjectGetPropertyData(id, &address, 0, nil, &pidSize, &pid) != noErr || pid != me
        }
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.readMic() }
        }
        micListener = listener
        for id in processes { AudioObjectAddPropertyListenerBlock(id, &address, .main, listener) }
        readMic() // an app that opens and records at once is new to the list: its start counts
    }

    private func isMicRunning() -> Bool {
        processes.contains { id in
            var flag: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            var address = Self.recording
            return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &flag) == noErr && flag != 0
        }
    }

    private func readMic() { update(mic: isMicRunning()) }

    private func bindCameras() {
        var address = Self.cameraRunning
        if let cameraListener {
            for id in cameras { CMIOObjectRemovePropertyListenerBlock(id, &address, .main, cameraListener) }
        }
        var list = Self.devices
        var size: UInt32 = 0
        CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &list, 0, nil, &size)
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &list, 0, nil, size, &used, &ids)
        cameras = ids
        let listener: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.readCameras() }
        }
        cameraListener = listener
        for id in ids { CMIOObjectAddPropertyListenerBlock(id, &address, .main, listener) }
        readCameras() // a camera plugged in already running counts as a start
    }

    private func isCameraRunning() -> Bool {
        cameras.contains { id in
            var flag: UInt32 = 0
            var used: UInt32 = 0
            var address = Self.cameraRunning
            return CMIOObjectGetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &flag) == noErr
                && flag != 0
        }
    }

    private func readCameras() { update(camera: isCameraRunning()) }

    private func update(camera: Bool? = nil, mic: Bool? = nil) {
        let cameraStarted = camera == true && !self.camera
        let started = cameraStarted || (mic == true && !self.mic)
        if let camera { self.camera = camera }
        if let mic { self.mic = mic }
        if started, ready { onStart?(self.camera, self.mic, cameraStarted) }
    }
}
