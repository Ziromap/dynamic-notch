import AppKit
import IslaCore
import SwiftUI

/// Ajustes, inside the island: tabs (show, hide, order), height, start at login, reset and quit.
struct SettingsWidget: View {
    let model: IslandModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header(tr("Pestañas", "Tabs"))
            TabSide(model: model, right: false)
            TabSide(model: model, right: true)
            note(tr("Arrastra las pestañas para ordenarlas o cambiarlas de lado. Las ocultas siguen avisándote junto al notch. Caben 9: para mostrar otra, oculta una.",
                    "Drag tabs to reorder them or move them to the other side. Hidden tabs still notify you beside the notch. 9 fit: hide one to show another."))

            SectionDivider()
            header(tr("Altura", "Height"))
            HeightSlider(title: tr("Mínima", "Minimum"), value: model.heights.min, range: IslandHeights.minRange) {
                model.setHeights(model.heights.with(min: $0))
            }
            HeightSlider(title: tr("Máxima", "Maximum"), value: model.heights.max, range: IslandHeights.maxRange) {
                model.setHeights(model.heights.with(max: $0))
            }
            note(tr("El contenido corto usa la mínima; el largo se desplaza a partir de la máxima. Se aplica al soltar.",
                    "Short content uses the minimum; longer content scrolls past the maximum. Applies when you let go."))
            NotchCalibration(model: model)
            note(tr("Si el notch se ve más alto o más bajo que la isla cerrada, ajústalo aquí. Se nota mejor con música sonando, a los lados del notch.",
                    "If the notch looks taller or shorter than the closed island, adjust it here. It’s easiest to see with music playing, beside the notch."))

            SectionDivider()
            header(tr("Tema", "Theme"))
            ThemePicker(model: model)
            note(tr("Al abrirse, la isla es Liquid Glass bajo un degradado negro. Desenfoque: cristal esmerilado, que sigue tu ajuste de Ajustes del Sistema › Apariencia. Cristal: siempre transparente (no depende de ese ajuste), curva lo de atrás en los bordes como la isla del iPhone. Cerrada sigue negra; con Reducir transparencia, siempre negra. Requiere macOS 26.",
                    "When open, the island is Liquid Glass under a black gradient. Blur: frosted glass that follows System Settings › Appearance. Glass: always see-through (whatever that setting), bending what's behind it at the edges like the iPhone's island. Closed, it stays black; with Reduce Transparency, always black. Needs macOS 26."))

            SectionDivider()
            header("General")
            option(tr("Mostrar los archivos del Estante con la isla cerrada", "Show Shelf files when the island is closed"),
                   isOn: Binding { model.shelfBadge } set: { model.shelfBadge = $0 })
            option(tr("Visualizador con el sonido real", "Visualizer follows the actual sound"), isOn: Binding { model.realVisualizer } set: { model.realVisualizer = $0 })
            note(model.realVisualizer && model.visualizerDenied
                 ? tr("Dynamic Notch no oye el sonido: permítelo en Ajustes del Sistema › Privacidad y seguridad › Grabación de audio del sistema, y vuelve a activar esta opción.",
                      "Dynamic Notch can’t hear the sound: allow it in System Settings › Privacy & Security › System Audio Recording, then turn this option on again.")
                 : tr("Mide lo que suena en tu Mac para mover las barras; no graba nada. macOS pedirá permiso de grabación de audio del sistema.",
                      "Measures what’s playing on your Mac to move the bars; nothing is recorded. macOS will ask for system audio recording permission."))
            option(tr("Mostrar los segundos en el reloj", "Show seconds on the clock"), isOn: Binding { model.clockSeconds } set: { model.clockSeconds = $0 })
            option(tr("Cambiar de pestaña al pasar el cursor", "Switch tabs on hover"), isOn: Binding { model.hoverTabs } set: { model.hoverTabs = $0 })
            option(tr("Mostrar el portapapeles al copiar o cortar", "Show the clipboard when you copy or cut"),
                   isOn: Binding { model.showClipboardOnCopy } set: { model.showClipboardOnCopy = $0 })
            option(tr("Atajos de teclado", "Keyboard shortcuts"), isOn: Binding { model.globalShortcuts } set: { model.globalShortcuts = $0 })
            note(tr("⌃⌥V abre el portapapeles · ⌃⌥S guarda lo seleccionado en Finder en el Estante · ⌃⌥A lo envía por AirDrop.",
                    "⌃⌥V opens the clipboard · ⌃⌥S saves the Finder selection to the Shelf · ⌃⌥A sends it with AirDrop."))
            option(tr("Cortar archivos en Finder con ⌘X", "Cut files in Finder with ⌘X"), isOn: Binding { model.finderCut } set: { model.finderCut = $0 })
            note(model.finderCut && !model.cutter.isRunning
                 ? tr("Falta el permiso: activa Dynamic Notch en Ajustes del Sistema › Privacidad y seguridad › Accesibilidad, y vuelve a encender esta opción.",
                      "Permission needed: turn on Dynamic Notch in System Settings › Privacy & Security › Accessibility, then turn this option on again.")
                 : tr("⌘X y luego ⌘V mueven los archivos, como en Windows. macOS te pedirá permiso de Accesibilidad para Dynamic Notch.",
                      "⌘X then ⌘V moves files, as in Windows. macOS will ask for Accessibility permission for Dynamic Notch."))
            LoginItemToggle()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(.green)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(spacing: 8) {
                pill(tr("Restablecer todo", "Reset all"), disabled: model.tabOrder == IslandTab.rowTabs && model.hiddenTabs == IslandModel.defaultHidden
                                                    && model.rightTabs == IslandModel.defaultRightTabs
                                                    && model.heights == .standard && model.hoverTabs && model.showClipboardOnCopy && model.globalShortcuts && !model.finderCut && !model.clockSeconds && model.theme == .classic && model.shelfBadge && !model.realVisualizer) {
                    model.resetTabs()
                    model.setHeights(.standard)
                    model.hoverTabs = true
                    model.showClipboardOnCopy = true
                    model.globalShortcuts = true
                    model.finderCut = false
                    model.clockSeconds = false
                    model.theme = .classic
                    model.shelfBadge = true
                    model.realVisualizer = false
                }
                pill(tr("Salir de Dynamic Notch", "Quit Dynamic Notch"), disabled: false) { NSApp.terminate(nil) }
            }

            SectionDivider()
            header(tr("Acerca de", "About"))
            HStack(spacing: 10) {
                Image(systemName: "capsule.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Dynamic Notch \(Self.version)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    Text(tr("Creada por Jarov Dávila", "Made by Jarov Dávila")).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityElement(children: .combine)
        }
        .environment(\.colorScheme, .dark)
    }

    /// "0.5" from the app's Info.plist; "dev" when run straight from `swift run`.
    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.45))
            .padding(.leading, 4)
    }

    private func option(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(.green)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.4))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private func pill(_ title: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .foregroundStyle(.white.opacity(disabled ? 0.35 : 1))
                .background(.white.opacity(disabled ? 0.06 : 0.14), in: Capsule())
        }
        .buttonStyle(PressScale())
        .disabled(disabled)
    }
}

/// One side of the camera: its tabs in order, a place to drop tabs dragged from anywhere in the list.
private struct TabSide: View {
    let model: IslandModel
    let right: Bool
    @State private var targeted = false
    @State private var refused = false

    var body: some View {
        let tabs = model.tabOrder.filter { model.rightTabs.contains($0) == right }
        VStack(alignment: .leading, spacing: 4) {
            Text(right ? tr("Derecha de la cámara · máx. 3", "Right of the camera · max. 3")
                       : tr("Izquierda de la cámara · máx. 6", "Left of the camera · max. 6"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(refused ? .orange : .white.opacity(0.35))
                .padding(.leading, 6)
            ForEach(tabs, id: \.self) { tab in
                TabSettingRow(model: model, tab: tab, right: right, drop: drop)
            }
            if tabs.isEmpty {
                Text(tr("Suelta aquí una pestaña", "Drop a tab here"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
        }
        .padding(4)
        .background(.white.opacity(targeted ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        // Dropped on the side but not on a row: last on this side.
        .dropDestination(for: String.self) { items, _ in drop(items, before: nil) } isTargeted: { targeted = $0 }
    }

    private func drop(_ items: [String], before target: IslandTab?) -> Bool {
        guard let tab = items.first.flatMap(IslandTab.init(rawValue:)), tab != .settings else { return false }
        let placed = model.placeTab(tab, right: right, before: target)
        if !placed { refused = true; Task { try? await Task.sleep(for: .seconds(1.2)); refused = false } }
        return placed
    }
}

/// One tab: shown or hidden, dragged by its handle to another place or side.
private struct TabSettingRow: View {
    let model: IslandModel
    let tab: IslandTab
    let right: Bool
    let drop: ([String], IslandTab?) -> Bool
    @State private var targeted = false

    var body: some View {
        let visible = !model.hiddenTabs.contains(tab)
        HStack(spacing: 10) {
            Button { model.setTab(tab, visible: !visible) } label: {
                HStack(spacing: 10) {
                    Image(systemName: visible ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15))
                        .foregroundStyle(visible ? .white : .white.opacity(0.35))
                    Image(systemName: tab.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 18)
                    Text(tab.title).font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                }
                .foregroundStyle(.white.opacity(visible ? 0.9 : 0.45))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // One tab always stays; and the row holds 9, so a 10th waits until you hide another.
            .disabled(visible ? model.visibleTabs.count == 1 : model.visibleTabs.count >= IslandModel.maxVisibleTabs)
            .accessibilityLabel(tab.title)
            .accessibilityValue(visible ? tr("Visible", "Shown") : tr("Oculta", "Hidden"))

            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
                .frame(width: 26, height: 22)
                .contentShape(Rectangle())
                .help(tr("Arrastra para mover", "Drag to move"))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(.white.opacity(targeted ? 0.16 : 0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .top) { // where the dragged tab will land: just above this one
            if targeted { Capsule().fill(.white.opacity(0.7)).frame(height: 2).offset(y: -3) }
        }
        .draggable(tab.rawValue) {
            Label(tab.title, systemImage: tab.icon)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.black.opacity(0.85), in: Capsule())
                .foregroundStyle(.white)
        }
        .dropDestination(for: String.self) { items, _ in drop(items, tab) } isTargeted: { targeted = $0 }
        // Dragging needs a pointer: VoiceOver and the keyboard get the same moves as actions.
        .accessibilityAction(named: tr("Subir", "Move up")) { model.nudgeTab(tab, by: -1) }
        .accessibilityAction(named: tr("Bajar", "Move down")) { model.nudgeTab(tab, by: 1) }
        .accessibilityAction(named: right ? tr("Mover a la izquierda", "Move left") : tr("Mover a la derecha", "Move right")) {
            model.placeTab(tab, right: !right, before: nil)
        }
    }
}

/// Clásico (black) or Cristal líquido.
private struct ThemePicker: View {
    let model: IslandModel

    var body: some View {
        HStack(spacing: 6) {
            choice(tr("Clásico", "Classic"), .classic)
            choice(tr("Desenfoque", "Blur"), .blur)
            choice(tr("Cristal", "Glass"), .glass)
        }
    }

    private func choice(_ title: String, _ theme: IslandTheme) -> some View {
        let on = model.theme == theme
        return Button { model.theme = theme } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? .black : .white.opacity(0.85))
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(on ? .white : .white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Fine-tunes the closed island's height to the real notch, half a point at a time.
private struct NotchCalibration: View {
    let model: IslandModel

    var body: some View {
        let value = model.notchExtra
        let range = NotchGeometry.extraHeightRange
        HStack(spacing: 10) {
            Text("Notch").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                .frame(width: 56, alignment: .leading)
            Spacer(minLength: 0)
            step("minus", tr("Más corta", "Shorter"), enabled: value > Double(range.lowerBound)) { model.setNotchExtra(value - 0.5) }
            Text(value.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))) + " pt")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 56)
            step("plus", tr("Más alta", "Taller"), enabled: value < Double(range.upperBound)) { model.setNotchExtra(value + 0.5) }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Altura del notch", "Notch height"))
        .accessibilityValue(value.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
                            + tr(" puntos", " points"))
    }

    private func step(_ icon: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(enabled ? 0.8 : 0.2))
                .frame(width: 24, height: 22)
                .background(.white.opacity(enabled ? 0.1 : 0.03), in: Capsule())
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// A height slider. It edits a draft and applies it when you let go: applying while dragging would
/// resize the island under the cursor and move the slider you're holding.
private struct HeightSlider: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let apply: (Double) -> Void
    @State private var draft: Double?
    @State private var dragging = false

    var body: some View {
        let shown = draft ?? value
        HStack(spacing: 12) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                .frame(width: 56, alignment: .leading)
            // Rounded to 10 pt here rather than with `step:`, which would draw a tick for every value.
            Slider(value: Binding(get: { shown }, set: { raw in
                let new = (raw / 10).rounded() * 10
                // VoiceOver and keyboard steps arrive without a drag: apply them at once.
                if dragging { draft = new } else { apply(new) }
            }), in: range) { editing in
                dragging = editing
                if !editing, let draft {
                    apply(draft)
                    self.draft = nil
                }
            }
            .tint(.white)
            .controlSize(.small)
            .accessibilityLabel(tr("Altura \(title.lowercased())", "\(title) height"))
            Text("\(Int(shown)) pt")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.5))
                .frame(width: 46, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
