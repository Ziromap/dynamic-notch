import AppKit
import IslaCore
import SwiftUI

/// Disk space and the cleaner, inside the Sistema tab. The deleting is done by limpieza-mac.sh (the script
/// from Limpieza Mac, unchanged): it only removes caches and leftovers that apps recreate on their own,
/// never documents, photos, games or iCloud, and skips anything whose app is open.
@MainActor @Observable
final class Storage {
    enum Phase: Equatable { case idle, scanning, confirming, cleaning, done(String) }

    private(set) var phase = Phase.idle
    private(set) var items: [CleanupItem] = []
    private(set) var free: Int64?
    private(set) var total: Int64?
    /// Items you unticked: left alone when you clean.
    private(set) var excluded: Set<String> = ["instaladores"] // your own files: only when you tick them
    @ObservationIgnored private var scannedAt: Date?
    @ObservationIgnored private var weeklyTask: Task<Void, Never>?
    /// Set by the island: cleaning finished, it may close now.
    @ObservationIgnored var onCleaningFinished: () -> Void = {}

    /// Cleaning holds the island open: closing it mid-way would hide whether it worked.
    var holdsIsland: Bool { phase == .cleaning }

    var selected: [CleanupItem] { items.filter { !$0.appOpen && !excluded.contains($0.id) } }
    var selectedBytes: Int64 { selected.reduce(0) { $0 + $1.bytes } }

    func toggle(_ item: CleanupItem) {
        if excluded.contains(item.id) { excluded.remove(item.id) } else { excluded.insert(item.id) }
    }

    /// When you open Sistema: analyses again only if the last look is more than 5 minutes old.
    func refreshIfStale() {
        readDisk()
        guard phase == .idle || phase.isDone, (scannedAt?.timeIntervalSinceNow ?? -.infinity) < -300 else { return }
        scan()
    }

    func scan() {
        guard phase != .cleaning, phase != .scanning, !isDemo else { return }
        phase = .scanning
        Task {
            items = Cleanup.parse(scan: await Self.run(["scan"]))
            scannedAt = Date()
            readDisk()
            if phase == .scanning { phase = .idle }
        }
    }

    func askToClean() { if !selected.isEmpty, phase == .idle || phase.isDone { phase = .confirming } }

    /// The island closed: an unanswered "¿Borrar…?" is a no.
    func cancel() { if phase == .confirming || phase.isDone { phase = .idle } }

    func clean() {
        guard phase == .confirming else { return }
        let ids = selected.map(\.id)
        let before = free ?? 0
        if isDemo { phase = .done(tr("Demo: no se borró nada", "Demo: nothing was deleted")); return } // QA hook never deletes
        phase = .cleaning
        Task {
            let output = await Self.run(["clean"] + ids)
            readDisk()
            let freed = max(0, (free ?? before) - before)
            let skipped = output.split(separator: "\n").filter { $0.hasPrefix("OMITIDO") }.count
            // Rescan before leaving .cleaning: no second clean can start on the old, already deleted list.
            items = Cleanup.parse(scan: await Self.run(["scan"]))
            scannedAt = Date()
            phase = .done(skipped == 0 ? tr("Liberados \(Self.format(freed))", "\(Self.format(freed)) freed")
                                       : tr("Liberados \(Self.format(freed)) · \(skipped) \(skipped == 1 ? "omitido" : "omitidos") (app abierta)",
                                            "\(Self.format(freed)) freed · \(skipped) skipped (app open)"))
            onCleaningFinished()
        }
    }

    /// Like Limpieza Mac's weekly question, now in the island: once a week, if there's at least 100 MB to
    /// free, `remind` is called. Sleeps in between: nothing runs while waiting.
    func startWeeklyReminder(busy: @escaping () -> Bool, _ remind: @escaping (Int64) -> Void) {
        weeklyTask = Task { [weak self] in
            while !Task.isCancelled {
                let last = UserDefaults.standard.object(forKey: "cleanupCheck") as? Date
                let due = Cleanup.nextCheck(after: last, now: Date())
                try? await Task.sleep(for: .seconds(max(60, due.timeIntervalSinceNow)))
                guard !Task.isCancelled, let self else { return }
                if busy() { continue } // try again in a minute
                UserDefaults.standard.set(Date(), forKey: "cleanupCheck")
                let found = Cleanup.parse(scan: await Self.run(["scan"]))
                let bytes = Cleanup.cleanable(found)
                if self.phase == .idle { self.items = found; self.scannedAt = Date() }
                if bytes >= Cleanup.worthIt, !busy() { remind(bytes) }
            }
        }
    }

    /// QA hook: a believable list, no script run.
    @ObservationIgnored private var isDemo = false

    func demo() {
        isDemo = true
        items = [
            CleanupItem(id: "xcode_derived", name: "Compilaciones de Xcode (DerivedData)", bytes: 3_400_000_000, detail: "", appOpen: false),
            CleanupItem(id: "browser", name: "Caché del navegador", bytes: 820_000_000, detail: "", appOpen: true),
            CleanupItem(id: "npm", name: "Caché de npm / npx", bytes: 410_000_000, detail: "", appOpen: false),
        ]
        scannedAt = Date()
        free = 212_000_000_000 // made up too: captures never show this Mac's disk
        total = 494_000_000_000
    }

    private func readDisk() {
        guard !isDemo else { return }
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        free = values?.volumeAvailableCapacityForImportantUsage
        total = values?.volumeTotalCapacity.map(Int64.init)
    }

    static func format(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

    /// The script inside the app; the project's copy when running the bare binary from the project folder
    /// (a relative path: `#filePath` would put your home folder's path into the shared app).
    private static var script: String {
        Bundle.main.path(forResource: "limpieza-mac", ofType: "sh")
            ?? URL(fileURLWithPath: "Resources/limpieza-mac.sh").standardizedFileURL.path
    }

    /// Runs the script off the main thread and returns what it printed.
    private nonisolated static func run(_ arguments: [String]) async -> String {
        let script = await script
        return await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [script] + arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return "" }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        }.value
    }
}

private extension Storage.Phase {
    var isDone: Bool { if case .done = self { true } else { false } }
}

// MARK: - Views

struct StorageSection: View {
    let storage: Storage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(tr("Almacenamiento", "Storage"))
            disk
            content
        }
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.85), value: storage.phase)
        .onAppear { storage.refreshIfStale() }
    }

    private var disk: some View {
        HStack(spacing: 12) {
            let used = storage.total.map { t in Double(t - (storage.free ?? 0)) / Double(max(t, 1)) } ?? 0
            ProgressRing(value: used, color: used > 0.9 ? .red : .white, lineWidth: 3.5)
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(storage.free.map { tr("\(Storage.format($0)) libres", "\(Storage.format($0)) available") } ?? "—")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(storage.total.map { tr("de \(Storage.format($0))", "of \(Storage.format($0))") } ?? "")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Button { storage.scan() } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 26, height: 26)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(PressScale())
            .disabled(storage.phase == .scanning || storage.phase == .cleaning)
            .help(tr("Analizar de nuevo", "Scan Again"))
            .accessibilityLabel(tr("Analizar de nuevo", "Scan again"))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder private var content: some View {
        switch storage.phase {
        case .scanning where storage.items.isEmpty:
            status(ProgressView().controlSize(.small), tr("Analizando…", "Scanning…"))
        case .cleaning:
            status(ProgressView().controlSize(.small), tr("Limpiando…", "Cleaning…"))
        case .confirming:
            confirm
        default:
            if case .done(let message) = storage.phase {
                status(Image(systemName: "checkmark.circle.fill").foregroundStyle(.green), message)
            }
            if storage.items.isEmpty, storage.phase == .idle {
                status(Image(systemName: "sparkles").foregroundStyle(.white.opacity(0.6)), tr("Todo limpio", "All clean"))
            } else if !storage.items.isEmpty {
                ForEach(storage.items) { CleanupRow(item: $0, storage: storage) }
                Button { storage.askToClean() } label: {
                    Text(storage.selected.isEmpty ? tr("Nada que limpiar", "Nothing to clean") : tr("Limpiar \(Storage.format(storage.selectedBytes))", "Clean \(Storage.format(storage.selectedBytes))"))
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .foregroundStyle(.white)
                        .background(.white.opacity(storage.selected.isEmpty ? 0.06 : 0.16), in: Capsule())
                }
                .buttonStyle(PressScale())
                .disabled(storage.selected.isEmpty)
            }
        }
    }

    /// Deleting always asks first, with what and how much.
    private var confirm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("¿Borrar \(Storage.format(storage.selectedBytes))?", "Delete \(Storage.format(storage.selectedBytes))?")).font(.system(size: 14, weight: .semibold))
            Text(tr("\(storage.selected.count) \(storage.selected.count == 1 ? "elemento" : "elementos") · las cachés se vuelven a crear solas; instaladores y perfiles viejos de Figma van a la Papelera. No toca documentos, fotos, juegos ni iCloud.",
                     "\(storage.selected.count) \(storage.selected.count == 1 ? "item" : "items") · caches are rebuilt automatically; installers and old Figma profiles go to the Trash. Documents, photos, games and iCloud aren’t touched."))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(tr("No", "Cancel")) { storage.cancel() }
                    .buttonStyle(PressScale())
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(.white.opacity(0.12), in: Capsule())
                Button(tr("Sí, limpiar", "Clean")) { storage.clean() }
                    .buttonStyle(PressScale())
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(.red.opacity(0.75), in: Capsule())
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
        }
        .foregroundStyle(.white)
        .padding(12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func status(_ icon: some View, _ text: String) -> some View {
        HStack(spacing: 8) {
            icon
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

private struct CleanupRow: View {
    let item: CleanupItem
    let storage: Storage

    var body: some View {
        let on = !item.appOpen && !storage.excluded.contains(item.id)
        Button { storage.toggle(item) } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(on ? .white : .white.opacity(0.35))
                Text(item.displayName).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(item.appOpen ? 0.45 : 0.9)).lineLimit(1)
                Spacer(minLength: 8)
                Text(item.appOpen ? tr("Cierra la app", "Quit the app") : (item.bytes > 0 ? Storage.format(item.bytes) : item.displayDetail))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(item.appOpen ? .orange.opacity(0.85) : .white.opacity(0.5))
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(item.appOpen || storage.phase == .cleaning)
        .accessibilityLabel(item.displayName)
        .accessibilityValue(item.appOpen ? tr("Cierra la app primero", "Quit the app first")
                            : on ? tr("Se limpiará", "Will be cleaned") : tr("No se limpiará", "Won’t be cleaned"))
    }
}

/// The cleanup script writes names in Spanish; English comes from each item's id.
extension CleanupItem {
    private static let english = [
        "brave": "Brave cache", "browser": "Browser cache", "npm": "npm / npx cache", "nodegyp": "node-gyp cache",
        "xcode_derived": "Xcode builds (DerivedData)", "xcode_devicesupport": "Xcode support for old iPhones (90+ days)",
        "simuladores": "Unavailable iOS simulators", "figma": "Figma cache and old profiles",
        "steam": "Steam store cache (games untouched)", "otras_apps": "Other apps' caches (Framer, Drive, AirDroid…)",
        "instaladores": ".dmg/.pkg installers in Downloads (30+ days)",
    ]

    var displayName: String { appLanguage == .spanish ? name : Self.english[id] ?? name }

    var displayDetail: String {
        appLanguage == .spanish ? detail
            : detail.replacingOccurrences(of: "carpetas/archivos", with: "folders/files")
                .replacingOccurrences(of: "simuladores", with: "simulators")
    }
}
