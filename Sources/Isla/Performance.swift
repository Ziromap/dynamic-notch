import AppKit
import Darwin
import IslaCore
import SwiftUI

/// CPU, memory and the apps using the most of it, read with public Mach and libproc calls: no permission.
/// Sampled every 2 s only while the Sistema tab shows (the view's task), never at rest.
@MainActor @Observable
final class Performance {
    struct HeavyApp: Identifiable, Equatable {
        let id: pid_t
        let name: String
        let icon: NSImage?
        let bytes: UInt64
        /// The app itself, so Quit reaches it even if its number were reused by another process meanwhile.
        let app: NSRunningApplication?
    }

    private(set) var cpu: Double?
    private(set) var memoryUsed: UInt64 = 0
    private(set) var memoryTotal = ProcessInfo.processInfo.physicalMemory
    private(set) var heavy: [HeavyApp] = []
    @ObservationIgnored private var ticks: [UInt32]?
    @ObservationIgnored private var isDemo = false

    /// QA hook: believable figures and made-up apps, so captures never show what's really running.
    func demo() {
        isDemo = true
        cpu = 0.23
        memoryUsed = 11_300_000_000
        memoryTotal = 24 << 30
        let icon = NSWorkspace.shared.icon(for: .application)
        heavy = [HeavyApp(id: -1, name: "Lumen Browser", icon: icon, bytes: 2_900_000_000, app: nil),
                 HeavyApp(id: -2, name: "Canvas Studio", icon: icon, bytes: 1_700_000_000, app: nil),
                 HeavyApp(id: -3, name: "Tidepool", icon: icon, bytes: 820_000_000, app: nil)]
    }

    /// The tab closed: the next CPU figure starts afresh instead of averaging the whole time away.
    func stop() { ticks = nil }

    func sample() {
        guard !isDemo else { return }
        if let now = Self.cpuTicks() {
            if let ticks { cpu = SystemLoad.cpuUsage(from: ticks, to: now) }
            ticks = now
        }
        memoryUsed = Self.used() ?? memoryUsed
        // Apps you can see and quit (Dock apps), not system processes; never Dynamic Notch or the Finder.
        let me = ProcessInfo.processInfo.processIdentifier
        heavy = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != me && $0.bundleIdentifier != "com.apple.finder" }
            .compactMap { app in
                Self.footprint(app.processIdentifier).map {
                    HeavyApp(id: app.processIdentifier, name: app.localizedName ?? "", icon: app.icon, bytes: $0, app: app)
                }
            }
            .sorted { $0.bytes > $1.bytes }
            .prefix(3).map { $0 }
    }

    /// Asks the app to quit, like Quit in its menu: it can save or ask first. Never forced.
    func quit(_ app: HeavyApp) {
        guard !isDemo, app.app?.isTerminated == false else { return }
        app.app?.terminate()
    }

    private static func cpuTicks() -> [UInt32]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks // (user, system, idle, nice)
        return [t.0, t.1, t.2, t.3]
    }

    private static func used() -> UInt64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = SystemLoad.usedPages(anonymous: UInt64(stats.internal_page_count), purgeable: UInt64(stats.purgeable_count),
                                         wired: UInt64(stats.wire_count), compressed: UInt64(stats.compressor_page_count))
        return pages * UInt64(getpagesize())
    }

    /// The app's memory as Activity Monitor's "Memory" column shows it (its physical footprint).
    private static func footprint(_ pid: pid_t) -> UInt64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? info.ri_phys_footprint : nil
    }
}

struct PerformanceSection: View {
    let performance: Performance
    @State private var confirming: pid_t?

    /// Memory counts in binary units, as Activity Monitor and About This Mac do (16 GB, not 17.18 GB).
    static func memory(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(tr("Rendimiento", "Performance"))
            HStack(spacing: 8) {
                gauge(value: performance.cpu ?? 0, label: "CPU",
                      detail: performance.cpu.map { "\(Int(($0 * 100).rounded())) %" } ?? "—")
                let memory = Double(performance.memoryUsed) / Double(max(performance.memoryTotal, 1))
                gauge(value: memory, label: tr("Memoria", "Memory"),
                      detail: "\(Self.memory(Int64(performance.memoryUsed))) / \(Self.memory(Int64(performance.memoryTotal)))")
            }
            if !performance.heavy.isEmpty {
                Text(tr("Apps que más memoria usan", "Apps using the most memory"))
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.35))
                    .padding(.leading, 6).padding(.top, 2)
                ForEach(performance.heavy) { row($0) }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: performance.heavy.map(\.id))
        .task {
            while !Task.isCancelled { // only while the tab shows
                performance.sample()
                try? await Task.sleep(for: .seconds(2))
            }
            performance.stop()
        }
    }

    private func gauge(value: Double, label: String, detail: String) -> some View {
        HStack(spacing: 10) {
            ProgressRing(value: value, color: value > 0.9 ? .red : value > 0.75 ? .orange : .white, lineWidth: 3.5)
                .frame(width: 26, height: 26)
                .animation(.easeInOut(duration: 0.5), value: value)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                Text(detail).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Quitting takes two clicks: "Cerrar", then "¿Cerrar?" in red for a few seconds.
    private func row(_ app: Performance.HeavyApp) -> some View {
        HStack(spacing: 10) {
            if let icon = app.icon { Image(nsImage: icon).resizable().frame(width: 22, height: 22) }
            Text(app.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
            Spacer()
            Text(Self.memory(Int64(app.bytes))).font(.system(size: 12, weight: .medium)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.6))
            let asking = confirming == app.id
            Button {
                if asking { performance.quit(app); confirming = nil } else {
                    confirming = app.id
                    Task { try? await Task.sleep(for: .seconds(3)); if confirming == app.id { confirming = nil } }
                }
            } label: {
                Text(asking ? tr("¿Cerrar?", "Quit?") : tr("Cerrar", "Quit"))
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(asking ? Color.red.opacity(0.75) : .white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(PressScale())
            .help(tr("Pide a \(app.name) que se cierre, como Salir en su menú: puede guardar o preguntarte antes",
                     "Asks \(app.name) to quit, like Quit in its menu: it can save or ask you first"))
            .accessibilityLabel(asking ? tr("Confirmar: cerrar \(app.name)", "Confirm: quit \(app.name)") : tr("Cerrar \(app.name)", "Quit \(app.name)"))
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
    }
}
