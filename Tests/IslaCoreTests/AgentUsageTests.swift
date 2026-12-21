import Foundation
import IslaCore
import Testing

@Suite struct AgentUsageTests {
    @Test func claudeAnswersInBlocks() {
        let log = """
        {"type":"user","timestamp":"2026-12-20T10:10:00.000Z","message":{"content":"secret prompt"}}
        {"type":"assistant","timestamp":"2026-12-20T10:12:00.000Z","requestId":"r1","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":90,"cache_creation_input_tokens":100,"cache_read_input_tokens":5000}}}
        {"type":"assistant","timestamp":"2026-12-20T10:12:01.000Z","requestId":"r1","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":90,"cache_creation_input_tokens":100}}}
        {"type":"assistant","timestamp":"2026-12-20T14:59:00.000Z","requestId":"r2","message":{"id":"m2","usage":{"input_tokens":1,"output_tokens":1}}}
        {"type":"assistant","timestamp":"2026-12-20T15:30:00.000Z","requestId":"r3","message":{"id":"m3","usage":{"input_tokens":5,"output_tokens":5}}}
        """
        let entries = AgentUsage.claudeEntries(log)
        #expect(entries.count == 4)
        #expect(entries[0].tokens == 200) // cache reads left out
        let blocks = AgentUsage.blocks(entries)
        #expect(blocks.count == 2)
        #expect(blocks[0].tokens == 202) // the repeated part counted once; 14:59 is still in the 10:00 block
        #expect(blocks[0].start == ISO8601DateFormatter().date(from: "2026-12-20T10:00:00Z"))
        #expect(blocks[1].start == ISO8601DateFormatter().date(from: "2026-12-20T15:00:00Z"))
        #expect(blocks[1].tokens == 10)
    }

    @Test func codexLatestLimits() throws {
        let log = """
        {"timestamp":"2026-12-20T10:00:00.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":10.0,"window_minutes":300,"resets_in_seconds":600}}}}
        {"timestamp":"2026-12-20T11:00:00.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":42.5,"window_minutes":300,"resets_at":1800000000},"secondary":{"used_percent":7.0,"window_minutes":10080}}}}
        """
        let limits = try #require(AgentUsage.codexLimits(log))
        #expect(limits.primary?.usedPercent == 42.5)
        #expect(limits.primary?.resets == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(limits.secondary?.windowMinutes == 10080)
        #expect(AgentUsage.codexLimits("{\"type\":\"other\"}") == nil)
    }
}
