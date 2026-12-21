import IslaCore
import Testing

@Suite struct SystemLoadTests {
    @Test func cpuShare() {
        #expect(SystemLoad.cpuUsage(from: [100, 50, 800, 0], to: [130, 60, 860, 0]) == 0.4)
        #expect(SystemLoad.cpuUsage(from: [UInt32.max - 9, 0, 0, 0], to: [10, 0, 20, 0]) == 0.5) // wrapped
        #expect(SystemLoad.cpuUsage(from: [1, 1, 1, 1], to: [1, 1, 1, 1]) == nil)
    }

    @Test func memoryUsed() {
        #expect(SystemLoad.usedPages(anonymous: 1000, purgeable: 200, wired: 300, compressed: 100) == 1200)
        #expect(SystemLoad.usedPages(anonymous: 10, purgeable: 50, wired: 5, compressed: 0) == 5)
    }
}
