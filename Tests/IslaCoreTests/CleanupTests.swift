import Foundation
import Testing
@testable import IslaCore

@Test func parsesScanOutputAndSkipsJunk() {
    let output = """
    brave|Caché de Brave|524288000|3 carpetas/archivos|1
    npm|Caché de npm / npx|104857600|2 carpetas/archivos|0
    garbage line
    simuladores|Simuladores de iOS que ya no sirven|0|4 simuladores|0
    """
    let items = Cleanup.parse(scan: output)
    #expect(items.map(\.id) == ["brave", "npm", "simuladores"])
    #expect(items[0].appOpen && !items[1].appOpen && items[2].detail == "4 simuladores")
    #expect(Cleanup.cleanable(items) == 104_857_600) // Brave is open: not counted
}

@Test func weeklyCheckIsDueAWeekAfterTheLastOne() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(Cleanup.nextCheck(after: nil, now: now) == now)
    #expect(Cleanup.nextCheck(after: now.addingTimeInterval(-86400), now: now) == now.addingTimeInterval(6 * 86400))
    #expect(Cleanup.nextCheck(after: now.addingTimeInterval(-30 * 86400), now: now) == now)
}
