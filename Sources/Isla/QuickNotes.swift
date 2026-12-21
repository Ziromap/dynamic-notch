import AppKit
import IslaCore

/// A note jotted in the island, kept as you type (nothing is lost if the island closes), then saved to
/// Apple Notes with one click.
@MainActor @Observable
final class QuickNotes {
    var draft = UserDefaults.standard.string(forKey: "quickNote") ?? "" {
        didSet { UserDefaults.standard.set(draft, forKey: "quickNote") }
    }
    enum Status: Equatable { case idle, saving, saved, denied, failed }
    private(set) var status = Status.idle

    var canSave: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && status != .saving }

    func save() {
        guard canSave else { return }
        let text = draft
        status = .saving
        Task {
            let error = await Self.run(NoteText.script(text))
            switch error {
            case nil:
                if draft == text { draft = "" } // anything typed meanwhile stays
                status = .saved
            case -1743: status = .denied // not allowed to control Notes
            default: status = .failed
            }
            try? await Task.sleep(for: .seconds(3))
            if status != .saving { status = .idle }
        }
    }

    /// Runs off the main thread (Notes may need to launch). nil on success, else the AppleScript error.
    private nonisolated static func run(_ source: String) async -> Int? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var error: NSDictionary?
                _ = NSAppleScript(source: source)?.executeAndReturnError(&error)
                continuation.resume(returning: error.map { ($0[NSAppleScript.errorNumber] as? Int) ?? -1 })
            }
        }
    }
}

import SwiftUI

/// The Notas rápidas tab: type, then "Guardar en Notas" (or ⌘↩).
struct QuickNotesWidget: View {
    let model: IslandModel
    /// The tallest the note may grow, from the maximum height in Ajustes; longer notes scroll.
    let room: CGFloat
    @FocusState private var focused: Bool
    @State private var selection: TextSelection?
    @State private var copied = false

    var body: some View {
        @Bindable var notes = model.notes
        // Minimal: the text sits straight on the island, a hairline under it, then the note and buttons.
        VStack(alignment: .leading, spacing: 6) {
            // The note's height as written (TextEditor pads lines 5 pt) sizes this in the same layout pass,
            // so the island grows with the note from the first frame (no jump when switching tabs).
            Text(notes.draft.hasSuffix("\n") || notes.draft.isEmpty ? notes.draft + " " : notes.draft)
                .font(.system(size: 14))
                .padding(.horizontal, 5)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .hidden()
                .frame(minHeight: 84, maxHeight: max(84, room - 44), alignment: .top)
                .overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        if notes.draft.isEmpty {
                            Text(tr("Escribe una nota… la primera línea será el título.", "Write a note… the first line becomes its title."))
                                .font(.system(size: 14)).foregroundStyle(.white.opacity(0.45))
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                        editor($notes.draft)
                    }
                }
                .clipped()
            Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)
            HStack(spacing: 10) {
                Text(statusText).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(notes.status == .denied || notes.status == .failed ? .orange : .white.opacity(0.55))
                    .lineLimit(2)
                    .accessibilityAddTraits(.updatesFrequently)
                Spacer(minLength: 8)
                Button(copied ? tr("Copiada", "Copied") : tr("Copiar", "Copy")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(notes.draft, forType: .string)
                    model.lastChangeCount = NSPasteboard.general.changeCount // not a new Portapapeles entry
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(1.2)); copied = false }
                }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(notes.draft.isEmpty ? 0.25 : 0.6))
                    .disabled(notes.draft.isEmpty)
                    .help(tr("Copiar toda la nota", "Copy the whole note"))
                Button(tr("Borrar", "Clear")) { notes.draft = "" }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(notes.draft.isEmpty ? 0.25 : 0.6))
                    .disabled(notes.draft.isEmpty)
                Button { notes.save() } label: {
                    Text(tr("Guardar en Notas", "Save to Notes"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(notes.canSave ? .black : .white.opacity(0.45))
                        .padding(.horizontal, 11).frame(height: 24)
                        .background(.white.opacity(notes.canSave ? 0.95 : 0.12), in: Capsule())
                }
                .buttonStyle(PressScale())
                .disabled(!notes.canSave)
                .keyboardShortcut(.return, modifiers: .command)
                .help(tr("Guardar en Notas (⌘↩)", "Save to Notes (⌘↩)"))
            }
        }
    }

    private func editor(_ draft: Binding<String>) -> some View {
        TextEditor(text: draft, selection: $selection)
            .font(.system(size: 14))
            .foregroundStyle(.white)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)
            .accessibilityLabel(tr("Nota rápida", "Quick note"))
            .focused($focused)
            // The island is key while open under the cursor: the cursor is in the note right away.
            .onAppear { focused = true }
            .onChange(of: draft.wrappedValue) { old, new in
                if let list = NoteText.bullets(old: old, new: new) { apply(list) }
            }
            .onKeyPress(keys: [.return]) { press in // Return on a bullet line continues (or ends) the list
                let text = draft.wrappedValue
                guard press.modifiers.isEmpty, case let .selection(range)? = selection?.indices, range.isEmpty,
                      let list = NoteText.newline(in: text, at: text.distance(from: text.startIndex, to: range.lowerBound))
                else { return .ignored }
                apply(list)
                return .handled
            }
    }

    private func apply(_ list: (text: String, cursor: Int)) {
        model.notes.draft = list.text
        selection = TextSelection(insertionPoint: list.text.index(list.text.startIndex, offsetBy: list.cursor))
    }

    private var statusText: String {
        switch model.notes.status {
        case .idle: tr("Se guarda sola mientras escribes; nada se pierde al cerrar Dynamic Notch.",
                       "Kept as you type; nothing is lost when Dynamic Notch closes.")
        case .saving: tr("Guardando…", "Saving…")
        case .saved: tr("Guardada en Notas", "Saved to Notes")
        case .denied: tr("Permite a Dynamic Notch usar Notas en Ajustes del Sistema › Privacidad y seguridad › Automatización.",
                         "Allow Dynamic Notch to use Notes in System Settings › Privacy & Security › Automation.")
        case .failed: tr("No se pudo guardar. Inténtalo de nuevo.", "Couldn't save. Try again.")
        }
    }
}
