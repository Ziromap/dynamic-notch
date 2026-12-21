import Foundation
import IslaCore
import SwiftUI

/// How much of Claude Code's and Codex's limits you've used, from the logs they keep on this Mac. Nothing goes
/// online and nothing but times and token counts is read. Refreshed every 30 s while the Sistema tab shows.
@MainActor @Observable
final class AgentMeter {
    struct Claude: Equatable {
        /// The block you're in, if you've used Claude Code in the last 5 hours.
        var current: AgentUsage.Block?
        /// Your biggest block of the last week: the yardstick, as your plan's limit isn't written anywhere.
        /// nil in your first block of the week: nothing to compare with yet.
        var record: Int?
    }

    private(set) var claude: Claude?
    private(set) var codex: (primary: AgentUsage.Limit?, secondary: AgentUsage.Limit?)?
    @ObservationIgnored private var isDemo = false
    /// Per log: how many bytes were read and what they held. Logs only grow, so each refresh reads just the
    /// new end of the ones that changed (the active session's can be hundreds of MB).
    @ObservationIgnored private var cache: [URL: (UInt64, [AgentUsage.Entry])] = [:]

    nonisolated static let claudeFolder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/projects")
    nonisolated static let codexFolder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".codex/sessions")

    /// Whether either agent is on this Mac, so the section only offers itself where it can show something.
    /// Checked once at launch, not on every redraw. shortcut: an agent installed later shows after a relaunch.
    static let available = [claudeFolder, codexFolder].contains { FileManager.default.fileExists(atPath: $0.path) }

    func demo() {
        isDemo = true
        claude = Claude(current: AgentUsage.Block(start: .now - 2 * 3600, end: .now + 3 * 3600 + 1200, tokens: 1_840_000),
                        record: 2_600_000)
        codex = (AgentUsage.Limit(usedPercent: 38, resets: .now + 2 * 3600, windowMinutes: 300),
                 AgentUsage.Limit(usedPercent: 12, resets: .now + 4 * 86400, windowMinutes: 10080))
    }

    /// A read in progress: coming back to the tab waits for it instead of starting a second 1 GB scan.
    @ObservationIgnored private var reading: Task<Void, Never>?

    func refresh() async {
        guard !isDemo else { return }
        if let reading { return await reading.value }
        let task = Task { await read() }
        reading = task
        await task.value
        reading = nil
    }

    private func read() async {
        let known = cache
        let (entries, fresh, codex) = await Task.detached(priority: .utility) { Self.read(known: known) }.value
        cache = fresh
        let weekAgo = Date.now - 7 * 86400
        let blocks = AgentUsage.blocks(entries).filter { $0.start > weekAgo } // a log can hold older answers
        let current = blocks.last.flatMap { $0.end > .now ? $0 : nil }
        // The yardstick is the week's other blocks: counting the current one would always read 100 %.
        let record = blocks.filter { $0 != current }.map(\.tokens).max()
        claude = blocks.isEmpty ? nil : Claude(current: current, record: record)
        // A limit whose reset has passed is back at zero.
        func reset(_ limit: AgentUsage.Limit?) -> AgentUsage.Limit? {
            guard var limit else { return nil }
            if let resets = limit.resets, resets < .now { limit.usedPercent = 0; limit.resets = nil }
            return limit
        }
        self.codex = codex.map { (reset($0.primary), reset($0.secondary)) }
    }

    /// Turned off: nothing kept.
    func clear() {
        reading?.cancel()
        cache = [:]
        claude = nil
        codex = nil
    }

    /// Reads the logs changed in the last week (Claude Code's in pieces, as they can be large).
    nonisolated private static func read(known: [URL: (UInt64, [AgentUsage.Entry])])
        -> ([AgentUsage.Entry], [URL: (UInt64, [AgentUsage.Entry])], (primary: AgentUsage.Limit?, secondary: AgentUsage.Limit?)?) {
        let weekAgo = Date.now - 7 * 86400
        var fresh: [URL: (UInt64, [AgentUsage.Entry])] = [:]
        for file in logs(in: claudeFolder, since: weekAgo) {
            let size = UInt64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            let cached = known[file].flatMap { $0.0 <= size ? $0 : nil } ?? (0, []) // shrank: read it again
            if cached.0 == size { fresh[file] = cached; continue }
            let (read, more) = entries(in: file, from: cached.0)
            fresh[file] = (read, cached.1 + more)
        }
        // Codex: the newest session holds its latest figures.
        let newest = logs(in: codexFolder, since: weekAgo).max {
            ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast)
                < ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast)
        }
        let codex = newest.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.flatMap(AgentUsage.codexLimits)
        return (fresh.values.flatMap(\.1), fresh, codex)
    }

    nonisolated private static func logs(in folder: URL, since: Date) -> [URL] {
        guard let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                                                       options: [.skipsHiddenFiles]) else { return [] }
        return walk.compactMap { $0 as? URL }.filter {
            $0.pathExtension == "jsonl"
                && ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) > since
        }
    }

    /// A log from byte `offset`, 1 MB at a time, whole lines only, so a big session never sits in memory at once.
    /// Returns where the last whole line ended: a line still being written is read next time.
    nonisolated private static func entries(in file: URL, from offset: UInt64) -> (UInt64, [AgentUsage.Entry]) {
        guard let handle = try? FileHandle(forReadingFrom: file), (try? handle.seek(toOffset: offset)) != nil
        else { return (offset, []) }
        defer { try? handle.close() }
        var entries: [AgentUsage.Entry] = [], rest = Data(), read = offset
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            rest.append(chunk)
            guard let cut = rest.lastIndex(of: 0x0A) else { continue }
            entries += AgentUsage.claudeEntries(String(decoding: rest[rest.startIndex..<cut], as: UTF8.self))
            read += UInt64(rest.distance(from: rest.startIndex, to: cut) + 1)
            rest = Data(rest[rest.index(after: cut)...])
        }
        return (read, entries)
    }
}

struct AgentSection: View {
    let meter: AgentMeter
    @Bindable var model: IslandModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(tr("Agentes de IA", "AI agents"))
            if !model.agentUsage {
                // Off until asked: it reads another app's logs, so you choose it.
                Button { model.agentUsage = true } label: {
                    Text(tr("Mostrar el uso de Claude Code y Codex", "Show Claude Code and Codex usage"))
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(PressScale())
                .help(tr("Lee en este Mac solo horas y cantidad de tokens de sus registros. Nada sale del Mac.",
                         "Reads only times and token counts from their logs on this Mac. Nothing leaves the Mac."))
            } else {
                if let claude = meter.claude { claudeRow(claude) }
                if let codex = meter.codex, let primary = codex.primary { codexRow(primary, week: codex.secondary) }
                if meter.claude == nil, meter.codex == nil {
                    Text(tr("Sin uso en la última semana", "No use in the last week"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.4))
                        .padding(.vertical, 4)
                }
            }
        }
        .task(id: model.agentUsage) {
            guard model.agentUsage else { meter.clear(); return }
            while !Task.isCancelled { // only while the tab shows
                await meter.refresh()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private func claudeRow(_ claude: AgentMeter.Claude) -> some View {
        let used = claude.current?.tokens ?? 0
        let share = claude.record.map { $0 > 0 ? Double(used) / Double($0) : 0 } ?? 0
        let detail = claude.current.map {
            tr("\(Self.tokens(used)) tokens · se reinicia a las \(Self.time($0.end))",
               "\(Self.tokens(used)) tokens · resets at \(Self.time($0.end))")
        } ?? tr("Sin uso en las últimas 5 h", "No use in the last 5 h")
        return row(name: "Claude Code", tint: Self.claudeTint, limit: false, value: share, detail: detail,
                   note: claude.current == nil ? nil : claude.record == nil
                       ? tr("Tu primer bloque de la semana: aún no hay con qué compararlo", "Your first block this week: nothing to compare it with yet")
                       : tr("\(Int((share * 100).rounded())) % de tu bloque más alto de la semana",
                                                          "\(Int((share * 100).rounded()))% of your biggest block this week"))
    }

    private func codexRow(_ limit: AgentUsage.Limit, week: AgentUsage.Limit?) -> some View {
        let resets = limit.resets.map { tr(" · se reinicia a las \(Self.time($0))", " · resets at \(Self.time($0))") } ?? ""
        return row(name: "Codex", tint: Self.codexTint, limit: true,
                   value: limit.usedPercent / 100,
                   detail: tr("\(Int(limit.usedPercent.rounded())) % usado", "\(Int(limit.usedPercent.rounded()))% used") + resets,
                   note: week.map { tr("Semana: \(Int($0.usedPercent.rounded())) %", "Week: \(Int($0.usedPercent.rounded()))%") })
    }

    // Both show </>: their logos are trademarks we can't ship. Each brand's colour tells them apart:
    // Claude's orange (#D97757) and, as OpenAI's own mark is black and white, Codex's blue.
    static let claudeTint = Color(red: 0.85, green: 0.47, blue: 0.34)
    static let codexTint = Color(red: 0.47, green: 0.55, blue: 1)

    /// `limit`: the value is a real limit (Codex), so red near the top; Claude's is only a comparison with your week.
    private func row(name: String, tint: Color, limit: Bool, value: Double, detail: String, note: String?) -> some View {
        HStack(spacing: 12) {
            // The agent's colour; red only when a real limit is nearly reached.
            ProgressRing(value: min(1, value), color: limit && value > 0.9 ? .red : tint, lineWidth: 3.5)
                .frame(width: 30, height: 30)
                .overlay {
                    Image(systemName: "chevron.left.forwardslash.chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                if let note { Text(note).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.4)) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    static func tokens(_ count: Int) -> String { count.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))) }
    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
