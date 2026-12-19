import CoreAudio
import Foundation
import IOKit.ps
import IslaCore
import Observation

/// Watches the Mac's battery (IOKit notifications, no polling) and Bluetooth devices' batteries.
@MainActor @Observable
final class PowerMonitor {
    private(set) var power: PowerState?
    /// When macOS expects the battery to be empty (or full, while charging): a countdown between its estimates.
    private(set) var estimateEnd: Date?
    private(set) var devices: [DeviceBattery] = []
    /// Paired but not connected now, with their last known levels.
    private(set) var recentDevices: [DeviceBattery] = []

    /// QA hook (ISLA_DEMO=battery): fixed sample readings that real ones don't overwrite.
    @ObservationIgnored private var isDemo = false

    /// QA hook: sample batteries; `charging: false` is the same scene before the chargers go in.
    func demo(charging: Bool = true) {
        isDemo = true
        let minutes = charging ? 83 : 312
        power = PowerState(percent: 64, isCharging: charging, onAC: charging, minutesRemaining: minutes, lowPower: true)
        estimateEnd = .now + Double(minutes * 60 + 12)
        var pods = DeviceBattery(id: "a", name: "AirPods Pro", kind: "Headphones", left: 87, right: 87, caseLevel: 40)
        pods.charging = charging
        var other = DeviceBattery(id: "b", name: "AirPods", kind: "Headphones", left: 60, right: 45, caseLevel: 70)
        other.caseCharging = charging
        devices = [pods, DeviceBattery(id: "m", name: "Magic Mouse", kind: "Mouse", main: 95)]
        recentDevices = [other]
    }

    @ObservationIgnored var onEvent: ((BatteryEvent) -> Void)?
    @ObservationIgnored private var watcher = BatteryWatcher()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private var refreshAgain = false

    func start() {
        // Mac battery: IOKit calls back on every power-source change (charger plugged, percent changed).
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.readPower() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        readPower()
        // Low Power Mode doesn't change the power source, so IOKit stays quiet about it.
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.readPower() }
        }

        // Headphones connecting change the audio device list: refresh right away instead of polling fast.
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.refreshDevicesSoon() }
        }

        // Slow background refresh for low-battery warnings of devices that stay connected.
        Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshDevices()
                try? await Task.sleep(for: .seconds(120))
            }
        }
    }

    private func readPower() {
        guard !isDemo, let state = Self.currentPower() else { return }
        // Restart the countdown only when macOS changes its estimate, so it keeps ticking between readings.
        if state.minutesRemaining != power?.minutesRemaining || state.isCharging != power?.isCharging {
            estimateEnd = state.minutesRemaining.map { .now + Double($0 * 60) }
        }
        power = state
        if let event = watcher.update(power: state) { onEvent?(event) }
    }

    /// AirPods report their levels a moment after connecting, so look twice.
    private func refreshDevicesSoon() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            for delay in [1.5, 5.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                await self?.refreshDevices()
            }
        }
    }

    /// One read at a time, applied in order; a request during a read queues exactly one more.
    private func refreshDevices() async {
        if isRefreshing { refreshAgain = true; return }
        isRefreshing = true
        defer { isRefreshing = false }
        repeat {
            refreshAgain = false
            guard let (devices, recent) = await Self.fetchDevices(), !isDemo else { continue } // failed read: keep what we know
            self.devices = devices
            self.recentDevices = recent
            for event in watcher.update(devices: devices) { onEvent?(event) }
        } while refreshAgain
    }

    /// `system_profiler` (≈0.1 s) reports AirPods left/right/case levels without Bluetooth permission.
    /// Fresh read, e.g. when the battery tab opens.
    func refreshNow() { Task { await refreshDevices() } }

    private nonisolated static func fetchDevices() async -> ([DeviceBattery], [DeviceBattery])? {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
            process.arguments = ["SPBluetoothDataType", "-json"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            // Never hang on a stuck bluetoothd: give up after 10 s.
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) { if process.isRunning { process.terminate() } }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            guard let connected = BluetoothReport.connectedDevices(fromJSON: data) else { return nil }
            let sources = AccessoryPower.sources(fromPmset: run("/usr/bin/pmset", ["-g", "accps"]))
            return (AccessoryPower.apply(sources, to: connected),
                    AccessoryPower.apply(sources, to: BluetoothReport.recentDevices(fromJSON: data) ?? []))
        }.value
    }

    /// Output of a quick system tool (≈10 ms); pmset writes device names in Mac Roman, not UTF-8.
    private nonisolated static func run(_ path: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) { if process.isRunning { process.terminate() } }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .macOSRoman) ?? ""
    }

    private static func currentPower() -> PowerState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = desc[kIOPSMaxCapacityKey] as? Int ?? 100
            let charging = desc[kIOPSIsChargingKey] as? Bool ?? false
            let minutes = desc[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            return PowerState(percent: max > 0 ? current * 100 / max : current,
                              isCharging: charging,
                              onAC: desc[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                              minutesRemaining: minutes.flatMap { $0 > 0 ? $0 : nil },
                              lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        }
        return nil
    }
}
