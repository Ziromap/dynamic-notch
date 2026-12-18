import AppKit
import CoreAudio
import IslaCore

/// Listens to what the Mac is playing (a Core Audio tap, macOS 14.2+) and turns it into bar heights for
/// the visualizer. Nothing is recorded or kept: each buffer is measured and dropped on the spot.
/// Needs "System Audio Recording" permission; denied, the tap hears only silence, so it gives up and the
/// bars keep their own animation.
@MainActor
final class AudioMeter {
    static let shared = AudioMeter()

    /// Never heard a sound after several seconds of music: permission was most likely denied.
    private(set) var seemsDenied = false
    var onDeniedChange: (() -> Void)?

    private var listeners: [ObjectIdentifier: (([Float]?) -> Void)] = [:]
    private var wanted = false

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "isla.audiometer", qos: .userInteractive)
    private var startedAt: Date?
    private var heardOnce = false
    private var lastSound: Date?
    private var stopTask: Task<Void, Never>?
    private var outputListener: AudioObjectPropertyListenerBlock?

    var isRunning: Bool { procID != nil }

    func listen(_ owner: AnyObject, _ update: @escaping ([Float]?) -> Void) {
        listeners[ObjectIdentifier(owner)] = update
        apply()
    }

    func stopListening(_ owner: AnyObject) {
        listeners[ObjectIdentifier(owner)] = nil
        apply()
    }

    /// Wanted: option on, music playing, motion allowed, island on screen. It also needs bars to show to.
    func setActive(_ on: Bool) {
        wanted = on
        apply()
    }

    /// Lets the next attempt try again (the user just turned the option on, maybe after granting access).
    func resetDenied() {
        seemsDenied = false
        heardOnce = false
        onDeniedChange?()
    }

    private func apply() {
        let run = wanted && !listeners.isEmpty && !seemsDenied
        if run {
            stopTask?.cancel()
            stopTask = nil
            if !isRunning { start() }
        } else if isRunning, stopTask == nil {
            // A short pause or a track change shouldn't tear the tap down and build it again.
            stopTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled, let self else { return }
                self.stopTask = nil
                self.stop()
            }
        }
    }

    private func start() {
        // Everything the Mac plays except Isla's own sounds.
        var own = AudioObjectID(kAudioObjectUnknown)
        var pid = getpid()
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var translate = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &translate,
                                   UInt32(MemoryLayout<pid_t>.size), &pid, &size, &own)
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: own == kAudioObjectUnknown ? [] : [own])
        description.isPrivate = true
        description.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(description, &tapID) == noErr else { return stop() }

        var format = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var formatAddress = address(kAudioTapPropertyFormat)
        guard AudioObjectGetPropertyData(tapID, &formatAddress, 0, nil, &size, &format) == noErr,
              format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & kAudioFormatFlagIsFloat != 0
        else { return stop() }

        // The output device clocks the aggregate (as in Apple's sample); without it, it may not start.
        guard let output = Self.defaultOutputUID() else { return stop() }
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Dynamic Notch visualizador",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: output,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &deviceID) == noErr else { return stop() }

        let analyser = Analyser(sampleRate: Float(format.mSampleRate), channels: Int(format.mChannelsPerFrame),
                                interleaved: format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0)
        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, deviceID, queue, Self.ioBlock(analyser))
        guard status == noErr, AudioDeviceStart(deviceID, procID) == noErr else { return stop() }
        startedAt = Date()

        // New output (AirPods, speakers) can mean a new sample rate and clock: start over on it.
        let listener = Self.outputChangedBlock()
        var defaultOutput = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultOutput, .main, listener)
        outputListener = listener
    }

    private func stop() {
        if let listener = outputListener {
            var defaultOutput = address(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultOutput, .main, listener)
            outputListener = nil
        }
        if let procID, deviceID != kAudioObjectUnknown {
            AudioDeviceStop(deviceID, procID)
            AudioDeviceDestroyIOProcID(deviceID, procID)
        }
        procID = nil
        if deviceID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(deviceID) }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        deviceID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
        startedAt = nil
        lastSound = nil
        listeners.values.forEach { $0(nil) }
    }

    private func received(_ levels: [Float]) {
        guard isRunning else { return } // a buffer that was already on its way when it stopped
        let now = Date()
        if levels.contains(where: { $0 > 0.02 }) {
            lastSound = now
            heardOnce = true
        } else if !heardOnce, let startedAt, now.timeIntervalSince(startedAt) > 8 {
            // Music has been playing for 8 s and not one sound came through: no permission.
            seemsDenied = true
            onDeniedChange?()
            stop()
            return
        }
        // Only real sound drives the bars; in a silence they go back to their own animation.
        let live = lastSound.map { now.timeIntervalSince($0) < 2 } ?? false
        listeners.values.forEach { $0(live ? levels : nil) }
    }

    // Built outside the main actor: Core Audio calls these on its own threads, and a closure written inside
    // this @MainActor class would carry a main-thread check that crashes there (it did, on the first sound).
    private nonisolated static func ioBlock(_ analyser: Analyser) -> AudioDeviceIOBlock {
        { _, input, _, _, _ in
            guard let levels = analyser.process(input) else { return }
            Task { @MainActor in AudioMeter.shared.received(levels) }
        }
    }

    private nonisolated static func outputChangedBlock() -> AudioObjectPropertyListenerBlock {
        { _, _ in
            Task { @MainActor in
                let meter = AudioMeter.shared
                guard meter.isRunning else { return }
                meter.stop()
                meter.apply()
            }
        }
    }

    private func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func defaultOutputUID() -> String? {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr
        else { return nil }
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioDevicePropertyDeviceUID
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr, let uid else { return nil }
        return uid.takeRetainedValue() as String
    }
}

/// Lives on the audio queue only: mixes each buffer to mono and measures it.
private final class Analyser: @unchecked Sendable {
    private var meter: SpectrumMeter
    private let channels: Int
    private let interleaved: Bool
    private var mono = [Float](repeating: 0, count: 1024)

    init(sampleRate: Float, channels: Int, interleaved: Bool) {
        meter = SpectrumMeter(sampleRate: sampleRate)
        self.channels = max(1, channels)
        self.interleaved = interleaved
    }

    func process(_ input: UnsafePointer<AudioBufferList>) -> [Float]? {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = buffers.first, first.mData != nil else { return nil }
        let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / (interleaved ? channels : 1)
        var result: [Float]?
        var start = 0
        while start < frames { // in chunks, whatever the device's buffer size
            let count = min(mono.count, frames - start)
            for f in 0..<count { mono[f] = sample(buffers, start + f) }
            if let levels = mono.withUnsafeBufferPointer({ meter.feed(UnsafeBufferPointer(rebasing: $0[0..<count])) }) {
                result = levels
            }
            start += count
        }
        guard let result else { return nil }
        return result // every window, about 47 a second: a hit shows as it lands
    }

    /// Average of the channels at one frame, so a part panned hard right still moves the bars.
    private func sample(_ buffers: UnsafeMutableAudioBufferListPointer, _ frame: Int) -> Float {
        var sum: Float = 0
        if interleaved {
            let data = buffers[0].mData!.assumingMemoryBound(to: Float.self)
            for c in 0..<channels { sum += data[frame * channels + c] }
            return sum / Float(channels)
        }
        for buffer in buffers { if let data = buffer.mData { sum += data.assumingMemoryBound(to: Float.self)[frame] } }
        return sum / Float(max(1, buffers.count))
    }
}
