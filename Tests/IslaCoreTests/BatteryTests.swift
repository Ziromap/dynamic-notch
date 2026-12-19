import Foundation
import Testing
@testable import IslaCore

@Test func parsesConnectedAirPodsOnly() throws {
    let json = """
    {"SPBluetoothDataType":[{
      "device_connected":[{"AirPods Pro 3":{"device_address":"AA","device_minorType":"Headphones",
        "device_batteryLevelLeft":"100%","device_batteryLevelRight":"95%","device_batteryLevelCase":"32%"}}],
      "device_not_connected":[{"Magic Mouse":{"device_address":"BB","device_batteryLevelMain":"5%"}}]
    }]}
    """
    let devices = BluetoothReport.connectedDevices(fromJSON: Data(json.utf8))
    #expect(devices == [DeviceBattery(id: "AirPods Pro 3", name: "AirPods Pro 3", kind: "Headphones",
                                      left: 100, right: 95, caseLevel: 32)])
    #expect(devices?.first?.lowest == 95)
    #expect(devices?.first?.symbol == "airpods.pro")
    #expect(BluetoothReport.recentDevices(fromJSON: Data(json.utf8)) == [DeviceBattery(id: "Magic Mouse", name: "Magic Mouse", main: 5)])
    #expect(BluetoothReport.connectedDevices(fromJSON: Data("nope".utf8)) == nil)
    #expect(BluetoothReport.connectedDevices(fromJSON: Data(#"{"SPBluetoothDataType":[{}]}"#.utf8)) == [])
}

@Test func chargerAndLowMacWarningsFireOnce() {
    var watcher = BatteryWatcher()
    #expect(watcher.update(power: PowerState(percent: 50, isCharging: false, onAC: false)) == nil)
    #expect(watcher.update(power: PowerState(percent: 19, isCharging: false, onAC: false)) == .macLow(percent: 19))
    #expect(watcher.update(power: PowerState(percent: 18, isCharging: false, onAC: false)) == nil)
    #expect(watcher.update(power: PowerState(percent: 9, isCharging: false, onAC: false)) == .macLow(percent: 9))
    #expect(watcher.update(power: PowerState(percent: 9, isCharging: true, onAC: true)) == .chargerConnected(percent: 9))
    #expect(watcher.update(power: PowerState(percent: 10, isCharging: true, onAC: true)) == nil)
}

@Test func deviceConnectAndLowEvents() {
    var watcher = BatteryWatcher()
    let mouse = DeviceBattery(id: "M", name: "Magic Mouse", kind: "Mouse", main: 80)
    #expect(watcher.update(devices: [mouse]).isEmpty) // already connected at launch: no event
    let pods = DeviceBattery(id: "P", name: "AirPods", left: 15, right: 40)
    #expect(watcher.update(devices: [mouse, pods]) == [.deviceConnected(pods), .deviceLow(pods, percent: 15)])
    #expect(watcher.update(devices: [mouse, pods]).isEmpty)
}

@Test func mergesAirPodsListedTwice() {
    // Real output from AirPods Pro 2: the audio link plus a BLE link from the case with only the case level.
    let json = """
    {"SPBluetoothDataType":[{"device_connected":[
      {"AirPods Pro 2":{"device_address":"BLE","device_batteryLevelCase":"57%"}},
      {"AirPods Pro 2":{"device_address":"AUDIO","device_minorType":"Headphones",
        "device_batteryLevelLeft":"100%","device_batteryLevelRight":"100%","device_batteryLevelCase":"56%"}}
    ]}]}
    """
    let devices = BluetoothReport.connectedDevices(fromJSON: Data(json.utf8))
    #expect(devices == [DeviceBattery(id: "AirPods Pro 2", name: "AirPods Pro 2", kind: "Headphones",
                                      left: 100, right: 100, caseLevel: 56)])
}

@Test func connectedDeviceIsNotAlsoListedAsRecent() {
    let json = """
    {"SPBluetoothDataType":[{
      "device_connected":[{"AirPods Pro 2":{"device_address":"AUDIO","device_batteryLevelLeft":"90%"}}],
      "device_not_connected":[{"AirPods Pro 2":{"device_address":"BLE","device_batteryLevelCase":"57%"}}]
    }]}
    """
    #expect(BluetoothReport.recentDevices(fromJSON: Data(json.utf8)) == [])
}

@Test func readsAccessoryChargingFromPmset() {
    let text = """
    Now drawing from 'AC Power'
     -InternalBattery-0 (id=1)\t100%; charged; 0:00 remaining present: true
     -Estuche de los AirPods Pro de Ana (id=2)\t50%; charging present: true
     -AirPods Pro de Ana (id=3)\t99%; discharging present: true
     -AirPods de Ana (id=4)\t80%; charging; 0:00 remaining present: true
    """
    let sources = AccessoryPower.sources(fromPmset: text)
    #expect(sources.map(\.name) == ["Estuche de los AirPods Pro de Ana", "AirPods Pro de Ana", "AirPods de Ana"])
    let pro = DeviceBattery(id: "a", name: "AirPods Pro de Ana", left: 99, right: 99, caseLevel: 50)
    let plain = DeviceBattery(id: "b", name: "AirPods de Ana", left: 80, right: 70)
    let result = AccessoryPower.apply(sources, to: [pro, plain])
    #expect(!result[0].charging && result[0].caseCharging)
    #expect(result[1].charging && !result[1].caseCharging) // "…AirPods Pro de Ana" is not the plain AirPods' case
    #expect(result[0].budsMatch && !result[1].budsMatch)
}

@Test func spokenDurations() {
    #expect(spokenDuration(seconds: 3 * 3600 + 22 * 60 + 12) == "3 horas, 22 minutos y 12 segundos")
    #expect(spokenDuration(seconds: 3600 + 60 + 1) == "1 hora, 1 minuto y 1 segundo")
    #expect(spokenDuration(seconds: 2 * 3600 + 5) == "2 horas y 5 segundos")
    #expect(spokenDuration(seconds: 45 * 60) == "45 minutos")
    #expect(spokenDuration(seconds: 0) == "0 segundos")
}

@Test func fillsMouseLevelFromPmset() {
    let text = " -Magic Mouse 2 (id=-495714304)\t95%; discharging present: true\n -Magic Keyboard (id=7)\t40%; charging present: true"
    let sources = AccessoryPower.sources(fromPmset: text)
    #expect(sources.map(\.percent) == [95, 40])
    let devices = AccessoryPower.apply(sources, to: [DeviceBattery(id: "m", name: "Magic Mouse 2", kind: "Mouse"),
                                                     DeviceBattery(id: "k", name: "Magic Keyboard", kind: "Keyboard")])
    #expect(devices[0].main == 95 && !devices[0].charging)
    #expect(devices[1].main == 40 && devices[1].charging)
}

@Test func headphonesNeverTakeOneBudAsTheirLevel() {
    let sources = AccessoryPower.sources(fromPmset: " -AirPods de Ana (id=1)\t100%; charging present: true\n -AirPods de Ana (id=2)\t99%; discharging present: true\n -Nada (id=3)\tpresent: true")
    #expect(sources.last?.percent == nil)
    let pods = AccessoryPower.apply(sources, to: [DeviceBattery(id: "a", name: "AirPods de Ana", kind: "Headphones")])[0]
    #expect(pods.main == nil && pods.charging)
}

@Test func devicesPickTheirSymbol() {
    #expect(DeviceBattery(id: "a", name: "Magic Trackpad").symbol == "rectangle.and.hand.point.up.left.fill")
    #expect(DeviceBattery(id: "b", name: "Mi ratón", kind: "Mouse").symbol == "magicmouse.fill")
    #expect(DeviceBattery(id: "c", name: "AirPods Max").symbol == "airpods.max")
}
