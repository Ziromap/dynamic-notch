import Foundation

/// The Mac's own battery.
public struct PowerState: Equatable, Sendable {
    public var percent: Int
    public var isCharging: Bool
    public var onAC: Bool
    /// Minutes to empty (on battery) or to full (charging); nil while macOS is still estimating.
    public var minutesRemaining: Int?
    /// Low Power Mode is on: the level shows yellow, as on iPhone.
    public var lowPower: Bool

    public init(percent: Int, isCharging: Bool, onAC: Bool, minutesRemaining: Int? = nil, lowPower: Bool = false) {
        self.percent = percent
        self.isCharging = isCharging
        self.onAC = onAC
        self.minutesRemaining = minutesRemaining
        self.lowPower = lowPower
    }
}

/// A connected Bluetooth device and whatever battery levels it reports (percent, 0–100).
public struct DeviceBattery: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var kind: String?
    public var main: Int?
    public var left: Int?
    public var right: Int?
    public var caseLevel: Int?
    /// The device (or its buds) / its case is on a charger now.
    public var charging = false
    public var caseCharging = false

    public init(id: String, name: String, kind: String? = nil, main: Int? = nil,
                left: Int? = nil, right: Int? = nil, caseLevel: Int? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.main = main
        self.left = left
        self.right = right
        self.caseLevel = caseLevel
    }

    /// The level that decides "needs charging". The case is left out: it's fine for it to be low.
    public var lowest: Int? { [main, left, right].compactMap { $0 }.min() }

    public var isEarbuds: Bool { left != nil || right != nil }

    /// Both buds at the same level read as one number.
    public var budsMatch: Bool { left != nil && left == right }

    var levelCount: Int { [main, left, right, caseLevel].compactMap { $0 }.count + (kind == nil ? 0 : 1) }

    /// SF Symbol for the device.
    public var symbol: String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpods.max" }
        if n.contains("airpods pro") { return "airpods.pro" }
        if n.contains("airpods") { return "airpods.gen3" }
        if n.contains("trackpad") || kind == "Trackpad" { return "rectangle.and.hand.point.up.left.fill" }
        if n.contains("beats") { return isEarbuds ? "beats.studiobuds" : "beats.headphones" }
        switch kind {
        case "Headphones", "Headset": return isEarbuds ? "airpods.gen3" : "headphones"
        case "Mouse": return "magicmouse.fill"
        case "Keyboard": return "keyboard.fill"
        case "Gamepad": return "gamecontroller.fill"
        default: return "dot.radiowaves.left.and.right"
        }
    }

    public var caseSymbol: String {
        name.lowercased().contains("pro") ? "airpods.pro.chargingcase.wireless.fill" : "airpods.chargingcase.fill"
    }
}

/// Parses `system_profiler SPBluetoothDataType -json`, which reports AirPods' left/right/case levels
/// without needing Bluetooth permission.
public enum BluetoothReport {
    /// nil when the output isn't a valid report (so a failed run isn't mistaken for "nothing connected").
    public static func connectedDevices(fromJSON data: Data) -> [DeviceBattery]? {
        devices(fromJSON: data, key: "device_connected")
    }

    /// Paired devices that aren't connected now but still have a last known battery reading
    /// (e.g. AirPods in use with the iPhone). Only those with a level are worth showing.
    public static func recentDevices(fromJSON data: Data) -> [DeviceBattery]? {
        let connected = Set(connectedDevices(fromJSON: data)?.map(\.name) ?? [])
        return devices(fromJSON: data, key: "device_not_connected")?
            .filter { ($0.lowest != nil || $0.caseLevel != nil) && !connected.contains($0.name) }
    }

    static func devices(fromJSON data: Data, key: String) -> [DeviceBattery]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        let devices = controllers.flatMap { controller -> [DeviceBattery] in
            let connected = controller[key] as? [[String: [String: Any]]] ?? []
            return connected.flatMap { entry in
                entry.map { name, info in
                    // The name is the id: one device can show up under several addresses (audio + BLE link),
                    // and an id that changed between reads would announce "connected" again.
                    DeviceBattery(id: name, name: name,
                                  kind: info["device_minorType"] as? String,
                                  main: percent(info["device_batteryLevelMain"]),
                                  left: percent(info["device_batteryLevelLeft"]),
                                  right: percent(info["device_batteryLevelRight"]),
                                  caseLevel: percent(info["device_batteryLevelCase"]))
                }
            }
        }
        return merged(devices)
    }

    /// AirPods show up twice under one name: the audio link and a Bluetooth LE link from the case that
    /// only reports the case level. Merge same-named entries into one.
    static func merged(_ devices: [DeviceBattery]) -> [DeviceBattery] {
        var result: [DeviceBattery] = []
        for device in devices {
            guard let i = result.firstIndex(where: { $0.name == device.name }) else { result.append(device); continue }
            let (primary, other) = device.levelCount > result[i].levelCount ? (device, result[i]) : (result[i], device)
            var merged = primary
            merged.kind = primary.kind ?? other.kind
            merged.main = primary.main ?? other.main
            merged.left = primary.left ?? other.left
            merged.right = primary.right ?? other.right
            merged.caseLevel = primary.caseLevel ?? other.caseLevel
            result[i] = merged
        }
        return result
    }

    /// "56%" → 56
    static func percent(_ value: Any?) -> Int? {
        (value as? String).flatMap { Int($0.trimmingCharacters(in: CharacterSet(charactersIn: "% "))) }
    }
}

public enum BatteryEvent: Equatable, Sendable {
    case chargerConnected(percent: Int)
    case macLow(percent: Int)
    case deviceConnected(DeviceBattery)
    case deviceLow(DeviceBattery, percent: Int)
}

/// Turns successive battery readings into one-off events, so each warning fires once per threshold.
public struct BatteryWatcher: Sendable {
    public static let thresholds = [20, 10]

    private var lastPower: PowerState?
    private var macWarnedAt: Int?
    private var knownDevices: Set<String>?
    private var deviceWarnedAt: [String: Int] = [:]

    public init() {}

    public mutating func update(power: PowerState) -> BatteryEvent? {
        defer { lastPower = power }
        if power.onAC {
            macWarnedAt = nil
            if let last = lastPower, !last.onAC { return .chargerConnected(percent: power.percent) }
            return nil
        }
        guard let threshold = Self.thresholds.last(where: { power.percent <= $0 }),
              threshold < (macWarnedAt ?? .max) else { return nil }
        macWarnedAt = threshold
        return .macLow(percent: power.percent)
    }

    /// The first reading only learns what's already connected (no "connected" event at launch).
    public mutating func update(devices: [DeviceBattery]) -> [BatteryEvent] {
        var events: [BatteryEvent] = []
        if let known = knownDevices {
            events += devices.filter { !known.contains($0.id) }.map(BatteryEvent.deviceConnected)
        }
        knownDevices = Set(devices.map(\.id))
        for device in devices {
            guard let level = device.lowest else { continue }
            if level > Self.thresholds[0] + 5 { deviceWarnedAt[device.id] = nil; continue }
            guard let threshold = Self.thresholds.last(where: { level <= $0 }),
                  threshold < (deviceWarnedAt[device.id] ?? .max) else { continue }
            deviceWarnedAt[device.id] = threshold
            events.append(.deviceLow(device, percent: level))
        }
        return events
    }
}

/// Parses `pmset -g accps`, the only public place that says whether AirPods and their case are charging.
/// Lines look like ` -Estuche de los AirPods Pro de Ana (id=4529)\t50%; discharging present: true`.
public enum AccessoryPower {
    public struct Source: Equatable, Sendable {
        public var name: String
        public var percent: Int?
        public var charging: Bool
    }

    public static func sources(fromPmset text: String) -> [Source] {
        text.split(separator: "\n").compactMap { line in
            guard let dash = line.firstIndex(of: "-"), let id = line.range(of: " (id=") else { return nil }
            let name = String(line[line.index(after: dash)..<id.lowerBound])
            guard !name.hasPrefix("InternalBattery") else { return nil }
            let percent = line[id.upperBound...].split(separator: "\t").dropFirst().first
                .flatMap { $0.split(separator: "%").first }.flatMap { Int($0) }
            return Source(name: name, percent: percent, charging: line.contains("; charging"))
        }
    }

    /// Marks what is charging, and fills in levels Bluetooth's report leaves out (a Magic Mouse's, a case's).
    /// A source named exactly like the device is a bud (or the device itself);
    /// one whose name ends with the device's ("Estuche de los AirPods…") is its case.
    public static func apply(_ sources: [Source], to devices: [DeviceBattery]) -> [DeviceBattery] {
        devices.map { device in
            var device = device
            device.charging = sources.contains { $0.name == device.name && $0.charging }
            device.caseCharging = sources.contains { $0.name.hasSuffix(" " + device.name) && $0.charging }
            // Headphones' buds can arrive a moment late: never mistake one bud's level for the whole device's.
            let headphones = device.kind == "Headphones" || device.kind == "Headset" || device.caseLevel != nil
            if device.main == nil, !device.isEarbuds, !headphones {
                device.main = sources.first { $0.name == device.name }?.percent
            }
            if device.caseLevel == nil, headphones || device.isEarbuds {
                device.caseLevel = sources.first { $0.name.hasSuffix(" " + device.name) }?.percent
            }
            return device
        }
    }
}

/// "3 horas, 22 minutos y 12 segundos"; zero parts are left out.
public func spokenDuration(seconds: Int) -> String {
    let parts = [(seconds / 3600, "hora", "horas"), (seconds % 3600 / 60, "minuto", "minutos"), (seconds % 60, "segundo", "segundos")]
        .filter { $0.0 > 0 }
        .map { "\($0.0) \($0.0 == 1 ? $0.1 : $0.2)" }
    guard let last = parts.last else { return "0 segundos" }
    return parts.count == 1 ? last : parts.dropLast().joined(separator: ", ") + " y " + last
}
