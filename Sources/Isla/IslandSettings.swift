import AppKit
import IslaCore
import SwiftUI

/// Ajustes, inside the island: tabs (show, hide, order), height, start at login, reset and quit.
/// Ajustes, sorted into sections so each one fits the island without a long scroll.
enum SettingsSection: String, CaseIterable {
    case general, appearance, tabs, privacy, about

    var title: String {
        switch self {
        case .general: "General"
        case .appearance: tr("Apariencia", "Appearance")
        case .tabs: tr("Pestañas", "Tabs")
        case .privacy: tr("Privacidad", "Privacy")
        case .about: tr("Acerca de", "About")
        }
    }
}

/// Where the documents live, so the app and the README point at the same pages.
enum AppLinks {
    static let repo = URL(string: "https://github.com/Ziromap/dynamic-notch")!
    // Each document is in Spanish, then English: the English reader lands on their half.
    static let privacy = URL(string: "https://github.com/Ziromap/dynamic-notch/blob/main/PRIVACY.md" + tr("#politica-de-privacidad", ""))!
    static let terms = URL(string: "https://github.com/Ziromap/dynamic-notch/blob/main/TERMS.md" + tr("#terminos-de-uso", ""))!
    static let license = URL(string: "https://github.com/Ziromap/dynamic-notch/blob/main/LICENSE")!
    static let issues = URL(string: "https://github.com/Ziromap/dynamic-notch/issues")!
    static let author = URL(string: "https://github.com/Ziromap")!
    /// The author's GitHub photo, shipped in the app (swift run reads it from the repo).
    static let authorPhoto = Bundle.main.image(forResource: "Author") ?? NSImage(contentsOfFile: "Resources/Author.png")
    static let systemPrivacy = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!
}

struct SettingsWidget: View {
    let model: IslandModel
    @AppStorage("calendarApp") private var calendarApp = "apple"
    @AppStorage("calendarView") private var calendarView = CalendarMode.list
    @AppStorage("calendarHidesEvents") private var calendarHidesEvents = false
    // QA: ISLA_SECTION=appearance… opens Ajustes on that section, for screenshots.
    @State private var section = QA.env["ISLA_SECTION"].flatMap(SettingsSection.init(rawValue:)) ?? .general

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionPicker(selection: $section)
            switch section {
            case .general: general
            case .appearance: appearance
            case .tabs: tabs
            case .privacy: privacy
            case .about: about
            }
        }
        .environment(\.colorScheme, .dark)
        .task {
            // QA: ISLA_SECTION_CYCLE=privacy,about alternates sections every 1.5 s, to record the switch.
            let cycle = (QA.env["ISLA_SECTION_CYCLE"] ?? "").split(separator: ",")
                .compactMap { SettingsSection(rawValue: String($0)) }
            guard cycle.count > 1 else { return }
            for i in 0... {
                try? await Task.sleep(for: .seconds(1.5))
                if Task.isCancelled { return }
                section = cycle[i % cycle.count]
            }
        }
    }

    @ViewBuilder private var general: some View {
        LoginItemToggle()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(.green)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        SectionDivider()
        header(tr("Abrir Dynamic Notch", "Opening Dynamic Notch"))
        option(tr("Con un clic", "With a click"), isOn: Binding { model.openOnClick } set: { model.openOnClick = $0 })
        note(tr("Al pasar el cursor crece un poco; haz clic para abrirlo. Apagado, se abre solo con pasar el cursor.",
                "Hovering makes it a little bigger; click to open it. Off, it opens when you hover."))
        option(tr("Respuesta háptica", "Haptic feedback"), isOn: Binding { model.haptics } set: { model.haptics = $0 })
        note(tr("Un toque suave en el trackpad al crecer y al abrirse.", "A light tap on the trackpad as it grows and opens."))

        SectionDivider()
        header(tr("Comportamiento", "Behavior"))
        option(tr("Cambiar de pestaña al pasar el cursor", "Switch tabs on hover"), isOn: Binding { model.hoverTabs } set: { model.hoverTabs = $0 })
        option(tr("Mostrar los archivos del Estante con Dynamic Notch cerrado", "Show Shelf files when Dynamic Notch is closed"),
               isOn: Binding { model.shelfBadge } set: { model.shelfBadge = $0 })
        option(tr("Mostrar el volumen junto al notch al cambiarlo", "Show the volume beside the notch when it changes"),
               isOn: Binding { model.volumeNotice } set: { model.volumeNotice = $0 })
        option(tr("Mostrar los segundos en el reloj", "Show seconds on the clock"), isOn: Binding { model.clockSeconds } set: { model.clockSeconds = $0 })

        option(tr("No tapar los menús de la app", "Keep clear of the app’s menus"), isOn: Binding { model.clearMenus } set: { model.clearMenus = $0 })
        note(model.clearMenus && !PasteKey.allowed
             ? tr("Falta el permiso: activa Dynamic Notch en Ajustes del Sistema › Privacidad y seguridad › Accesibilidad.",
                  "Permission needed: turn on Dynamic Notch in System Settings › Privacy & Security › Accessibility.")
             : tr("Cuando los menús de la app llegan al notch, la música o el temporizador se esconden y queda solo el notch. macOS te pedirá permiso de Accesibilidad para Dynamic Notch.",
                  "When the app’s menus reach the notch, the music or timer beside it hides and only the notch stays. macOS will ask for Accessibility permission for Dynamic Notch."))

        SectionDivider()
        header(tr("Calendarios", "Calendars"))
        HStack(spacing: 6) {
            pickerChoice("Apple", on: calendarApp == "apple") { calendarApp = "apple" }
            pickerChoice("Google", on: calendarApp == "google") { calendarApp = "google" }
            pickerChoice("Outlook", on: calendarApp == "outlook") { calendarApp = "outlook" }
        }
        note(tr("Dónde se abre un evento al hacer clic en él.", "Where an event opens when you click it."))
        pill(tr("Añadir Google Calendar u Outlook…", "Add Google Calendar or Outlook…"), disabled: false) { CalendarMonitor.openAccounts() }
        note((model.calendar.accounts.isEmpty ? "" : tr("Cuentas en este Mac: ", "Accounts on this Mac: ") + model.calendar.accounts.formatted() + ". ")
             + tr("Añade tu cuenta (Google, o Microsoft Exchange para Outlook) y deja encendido Calendarios: sus eventos aparecen aquí solos. Elige qué calendarios ver en la pestaña Calendario.",
                  "Add your account (Google, or Microsoft Exchange for Outlook) and leave Calendars on: its events show up here by themselves. Choose which calendars to see in the Calendar tab."))

        SectionDivider()
        header(tr("Portapapeles", "Clipboard"))
        option(tr("Mostrar el portapapeles al copiar o cortar", "Show the clipboard when you copy or cut"),
               isOn: Binding { model.showClipboardOnCopy } set: { model.showClipboardOnCopy = $0 })
        option(tr("Pegar directamente al elegir con ⌃⌥V", "Paste directly when choosing with ⌃⌥V"),
               isOn: Binding { model.pasteDirectly } set: { model.pasteDirectly = $0 })
        note(model.pasteDirectly && !PasteKey.allowed
             ? tr("Falta el permiso: activa Dynamic Notch en Ajustes del Sistema › Privacidad y seguridad › Accesibilidad. Mientras tanto, se copia y lo pegas con ⌘V.",
                  "Permission needed: turn on Dynamic Notch in System Settings › Privacy & Security › Accessibility. Until then it's copied, and you paste it with ⌘V.")
             : tr("Apagado, se copia y lo pegas con ⌘V. macOS te pedirá permiso de Accesibilidad para Dynamic Notch.",
                  "Off, it's copied and you paste it with ⌘V. macOS will ask for Accessibility permission for Dynamic Notch."))
        option(tr("Recordar el historial al salir de la app", "Remember the history after quitting"),
               isOn: Binding { model.rememberClipboard } set: { model.rememberClipboard = $0 })
        note(tr("Guarda en tu Mac, sin cifrar, lo último que copiaste. Apagado, al salir solo queda lo que fijaste.",
                "Keeps what you copied on your Mac, unencrypted. Off, only what you pinned stays after quitting."))

        SectionDivider()
        header(tr("Idioma", "Language"))
        LanguagePicker()

        SectionDivider()
        header(tr("Atajos y Finder", "Shortcuts and Finder"))
        option(tr("Atajos de teclado", "Keyboard shortcuts"), isOn: Binding { model.globalShortcuts } set: { model.globalShortcuts = $0 })
        note(tr("⌃⌥V busca en el portapapeles · ⌃⌥S guarda lo seleccionado en Finder en el Estante · ⌃⌥A lo envía por AirDrop.",
                "⌃⌥V searches the clipboard · ⌃⌥S saves the Finder selection to the Shelf · ⌃⌥A sends it with AirDrop."))
        option(tr("Cortar archivos en Finder con ⌘X", "Cut files in Finder with ⌘X"), isOn: Binding { model.finderCut } set: { model.finderCut = $0 })
        note(model.finderCut && !model.cutter.isRunning
             ? tr("Falta el permiso: activa Dynamic Notch en Ajustes del Sistema › Privacidad y seguridad › Accesibilidad, y vuelve a encender esta opción.",
                  "Permission needed: turn on Dynamic Notch in System Settings › Privacy & Security › Accessibility, then turn this option on again.")
             : tr("⌘X y luego ⌘V mueven los archivos, como en Windows. macOS te pedirá permiso de Accesibilidad para Dynamic Notch.",
                  "⌘X then ⌘V moves files, as in Windows. macOS will ask for Accessibility permission for Dynamic Notch."))

        SectionDivider()
        pill(tr("Restablecer todos los ajustes", "Reset all settings"), disabled: isDefault) {
            model.resetTabs()
            model.resetSections()
            model.setHeights(.standard)
            model.hoverTabs = true
            model.openOnClick = true
            model.haptics = true
            model.showClipboardOnCopy = true
            model.globalShortcuts = true
            model.finderCut = false
            model.pasteDirectly = false
            model.clearMenus = false
            calendarApp = "apple"
            calendarView = .list
            calendarHidesEvents = false
            model.calendar.showAll()
            model.rememberClipboard = false
            model.clockSeconds = false
            model.coverFlow = false
            model.theme = .classic
            model.shelfBadge = true
            model.volumeNotice = true
            model.lyrics = false
            model.agentUsage = false
            model.realVisualizer = false
        }
        note(tr("Vuelve a dejar las pestañas, la altura, el tema, el visualizador y estas opciones como al instalar. No toca el idioma, el inicio de sesión, la calibración del notch, tus notas ni el Estante.",
                "Puts tabs, height, theme, the visualizer and these options back as they were when installed. Language, open at login, notch calibration, your notes and the Shelf stay."))
        SectionDivider()
        pill(tr("Ver la bienvenida otra vez", "Show the welcome again"), disabled: false) { model.showWelcome() }
        note(tr("Vuelve a mostrar la pantalla del primer arranque. No cambia ningún ajuste.",
                "Shows the first-launch screen again. No setting changes."))
    }

    private var isDefault: Bool {
        model.tabOrder == IslandTab.rowTabs && model.systemOrder == SystemSection.allCases && model.hiddenTabs == IslandModel.defaultHidden
            && model.rightTabs == IslandModel.defaultRightTabs
            && model.heights == .standard && model.hoverTabs && model.openOnClick && model.haptics && model.showClipboardOnCopy && model.globalShortcuts
            && !model.finderCut && !model.pasteDirectly && !model.clearMenus && calendarApp == "apple" && calendarView == .list && !calendarHidesEvents && model.calendar.hidden.isEmpty && !model.rememberClipboard && !model.clockSeconds && !model.coverFlow && model.theme == .classic && model.shelfBadge && model.volumeNotice && !model.lyrics && !model.agentUsage && !model.realVisualizer
    }

    @ViewBuilder private var appearance: some View {
        header(tr("Tema", "Theme"))
        ThemePicker(model: model)
        note(tr("Al abrirse, Dynamic Notch es Liquid Glass bajo un degradado negro. Desenfoque: cristal esmerilado, que sigue tu ajuste de Ajustes del Sistema › Apariencia. Cristal: siempre transparente (no depende de ese ajuste). Cerrado sigue negro; con Reducir transparencia, siempre negro. Requiere macOS 26.",
                "When open, Dynamic Notch is Liquid Glass under a black gradient. Blur: frosted glass that follows System Settings › Appearance. Glass: always see-through (whatever that setting). Closed, it stays black; with Reduce Transparency, always black. Needs macOS 26."))

        SectionDivider()
        header(tr("Reproductor", "Player"))
        HStack(spacing: 6) {
            pickerChoice(tr("Clásico", "Classic"), on: !model.coverFlow) { model.coverFlow = false }
            pickerChoice(tr("Carátulas", "Covers"), on: model.coverFlow) { model.coverFlow = true }
        }
        note(tr("Carátulas recorre los álbumes de la lista que suena: desliza con dos dedos o haz clic en una para verla, y clic en la del centro para reproducirla. También se cambia con el botón de la pestaña Música.",
                "Covers browses the albums of the playlist that’s playing: swipe with two fingers or click one to bring it in, and click the one in the middle to play it. You can also switch with the button on the Music tab."))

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

        SectionDivider()
        header("Notch")
        NotchCalibration(model: model)
        note(tr("Si el notch se ve más alto o más bajo que Dynamic Notch cerrado, ajústalo aquí. Se nota mejor con música sonando, a los lados del notch.",
                "If the notch looks taller or shorter than Dynamic Notch when closed, adjust it here. It’s easiest to see with music playing, beside the notch."))
    }

    @ViewBuilder private var tabs: some View {
        TabSide(model: model, right: false)
        TabSide(model: model, right: true)
        note(tr("Arrastra las pestañas para ordenarlas o cambiarlas de lado. Las ocultas siguen avisándote junto al notch. Caben 9: para mostrar otra, oculta una.",
                "Drag tabs to reorder them or move them to the other side. Hidden tabs still notify you beside the notch. 9 fit: hide one to show another."))
    }

    @ViewBuilder private var privacy: some View {
        note(tr("Tus datos se quedan en tu Mac: Dynamic Notch no tiene cuentas, anuncios ni estadísticas, y solo envía algo cuando tú lo pides (AirDrop, Notas). Solo se conecta a internet para la portada de la canción que suena en Spotify, para las tasas de cambio cuando escribes una divisa en la calculadora, para las letras si las activas y, si lo dejas activado, para buscar versiones nuevas.",
                "Your data stays on your Mac: Dynamic Notch has no accounts, ads or analytics, and only sends something when you ask (AirDrop, Notes). It only goes online for the artwork of the song playing in Spotify, for exchange rates when you type a currency in the calculator, for lyrics if you turn them on and, if you leave it on, to look for new versions."))
        option(tr("Buscar versiones nuevas", "Check for new versions"), isOn: Binding { model.updates.enabled } set: { model.updates.enabled = $0 })
        note(tr("Al abrir la app y una vez al día pregunta a GitHub cuál es la última versión y te avisa en Dynamic Notch. No envía tus datos ni instala nada.",
                "When the app opens and once a day it asks GitHub for the latest version and tells you in Dynamic Notch. It doesn’t send your data or install anything."))
        option(tr("Visualizador con el sonido real", "Visualizer follows the actual sound"), isOn: Binding { model.realVisualizer } set: { model.realVisualizer = $0 })
        note(model.realVisualizer && model.visualizerDenied
             ? tr("Dynamic Notch no oye el sonido: permítelo en Ajustes del Sistema › Privacidad y seguridad › Grabación de audio del sistema, y vuelve a activar esta opción.",
                  "Dynamic Notch can’t hear the sound: allow it in System Settings › Privacy & Security › System Audio Recording, then turn this option on again.")
             : tr("Mide lo que suena en tu Mac para mover las barras; no graba nada. macOS pedirá permiso de grabación de audio del sistema.",
                  "Measures what’s playing on your Mac to move the bars; nothing is recorded. macOS will ask for system audio recording permission."))

        SectionDivider()
        header(tr("Permisos, solo cuando usas la función", "Permissions, only when you use the feature"))
        permission("music.note", tr("Automatización", "Automation"),
                   tr("Música, Spotify, Finder y Notas: portada, controles, Estante y guardar notas", "Music, Spotify, Finder and Notes: artwork, controls, Shelf and saving notes"))
        permission("calendar", tr("Calendarios y Recordatorios", "Calendars and Reminders"),
                   tr("Ver tus eventos, añadir los que escribes y los recordatorios de hoy", "Seeing your events, adding the ones you write, and today’s reminders"))
        permission("camera.fill", tr("Cámara", "Camera"), tr("La pestaña Espejo; no graba nada", "The Mirror tab; nothing is recorded"))
        permission("keyboard", tr("Accesibilidad", "Accessibility"), tr("Solo si la activas: cortar con ⌘X, pegar directo, no tapar los menús y los botones de otras apps de música", "Only if you turn it on: cutting with ⌘X, pasting directly, keeping clear of menus and the buttons for other music apps"))
        HStack(spacing: 8) {
            link(tr("Política de privacidad", "Privacy Policy"), AppLinks.privacy)
            link(tr("Permisos de macOS", "macOS Permissions"), AppLinks.systemPrivacy)
        }
    }

    @ViewBuilder private var about: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Dynamic Notch").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Text(tr("Versión \(Self.version) · Licencia MIT", "Version \(Self.version) · MIT License"))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
            Button { NSWorkspace.shared.open(AppLinks.author) } label: {
                HStack(spacing: 6) {
                    if let photo = AppLinks.authorPhoto {
                        Image(nsImage: photo).resizable().frame(width: 20, height: 20).clipShape(Circle())
                    }
                    Text("@Ziromap")
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.leading, AppLinks.authorPhoto == nil ? 10 : 3).padding(.trailing, 10).padding(.vertical, 3)
                .background(.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(tr("Creada por Ziromap, perfil en GitHub", "Made by Ziromap, GitHub profile"))
            .accessibilityAddTraits(.isLink)
            .help(tr("Creada por Ziromap", "Made by Ziromap"))
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        if let version = model.updates.available {
            Button { NSWorkspace.shared.open(UpdateChecker.releases) } label: {
                Label(tr("Descargar la versión \(version)", "Download version \(version)"), systemImage: "arrow.down.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .foregroundStyle(.black)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(PressScale())
            .accessibilityAddTraits(.isLink)
        }
        Button { NSWorkspace.shared.open(AppLinks.repo) } label: {
            Label(tr("Valora el proyecto en GitHub", "Star the project on GitHub"), systemImage: "star.fill")
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .foregroundStyle(.white)
                .background(.yellow.opacity(0.22), in: Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(.isLink)
        .help(tr("Una estrella en GitHub ayuda a que más gente la encuentre", "A star on GitHub helps more people find it"))
        SectionDivider()
        header(tr("Legal", "Legal"))
        HStack(spacing: 8) {
            link(tr("Términos de uso", "Terms of Use"), AppLinks.terms)
            link(tr("Privacidad", "Privacy"), AppLinks.privacy)
            link(tr("Licencia", "License"), AppLinks.license)
        }
        SectionDivider()
        header(tr("Ayuda y código", "Help and Code"))
        HStack(spacing: 8) {
            link(tr("Reportar un problema", "Report a Problem"), AppLinks.issues)
            link(tr("Código fuente", "Source Code"), AppLinks.repo)
        }
        note(tr("Dynamic Notch es gratuita y se ofrece tal cual, sin garantías. No está afiliada a Apple.",
                "Dynamic Notch is free and provided as is, without warranty. Not affiliated with Apple."))
        SectionDivider()
        pill(tr("Salir de Dynamic Notch", "Quit Dynamic Notch"), disabled: false) { NSApp.terminate(nil) }
    }

    /// A pill that opens a page in the browser; VoiceOver announces it as a link.
    private func link(_ title: String, _ url: URL) -> some View {
        pill(title, disabled: false) { NSWorkspace.shared.open(url) }
            .accessibilityAddTraits(.isLink)
            .help(url.absoluteString)
    }

    private func permission(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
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
        Toggle(isOn: isOn) { Text(title).frame(maxWidth: .infinity, alignment: .leading) } // switch on the right edge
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

/// One section of the Sistema tab, dragged to a new place.
struct SystemSectionRow: View {
    let model: IslandModel
    let section: SystemSection
    @State private var targeted = false

    /// A dragged section ("system:<name>") lands before `target`, or last with nil.
    static func drop(_ items: [String], model: IslandModel, before target: SystemSection?) -> Bool {
        guard let raw = items.first, raw.hasPrefix("system:"),
              let moved = SystemSection(rawValue: String(raw.dropFirst(7))) else { return false }
        model.moveSection(moved, before: target)
        return true
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: section.icon).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8)).frame(width: 18)
            Text(section.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
            Spacer()
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
                .frame(width: 26, height: 22)
                .help(tr("Arrastra para mover", "Drag to move"))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .contentShape(Rectangle())
        .background(.white.opacity(targeted ? 0.16 : 0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .top) { // where the dragged section will land: just above this one
            if targeted { Capsule().fill(.white.opacity(0.7)).frame(height: 2).offset(y: -3) }
        }
        .draggable("system:" + section.rawValue) {
            Label(section.title, systemImage: section.icon)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.black.opacity(0.85), in: Capsule())
                .foregroundStyle(.white)
        }
        .dropDestination(for: String.self) { items, _ in Self.drop(items, model: model, before: section) }
            isTargeted: { targeted = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: tr("Subir", "Move up")) { model.nudgeSection(section, by: -1) }
        .accessibilityAction(named: tr("Bajar", "Move down")) { model.nudgeSection(section, by: 1) }
    }
}

/// Below the last section: dropped here, a section goes last.
struct SystemSectionEnd: View {
    let model: IslandModel
    @State private var targeted = false

    var body: some View {
        Color.clear.frame(height: 18).contentShape(Rectangle())
            .overlay(alignment: .top) {
                if targeted { Capsule().fill(.white.opacity(0.7)).frame(height: 2).offset(y: -3) }
            }
            .dropDestination(for: String.self) { items, _ in SystemSectionRow.drop(items, model: model, before: nil) }
                isTargeted: { targeted = $0 }
            .accessibilityHidden(true)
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

/// The app's language: the Mac's, or Spanish or English for this app only. Stored the way macOS stores a
/// per-app language (AppleLanguages in the app's own domain), so the permission prompts follow it too.
/// Takes effect on relaunch, as in System Settings › Language & Region › Applications.
private struct LanguagePicker: View {
    private static let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
    @State private var chosen = (UserDefaults.standard.persistentDomain(forName: domain)?["AppleLanguages"] as? [String])?.first
    /// The relaunch didn't happen (unbundled run, or macOS refused to open the app): the choice applies next launch.
    @State private var nextLaunch = Bundle.main.bundleIdentifier == nil

    /// The choices, each in its own language so you can find yours whatever the app shows now.
    /// shortcut: two languages; a third means adding it here, to CFBundleLocalizations and to `tr`.
    private static let languages = [("es", "Español"), ("en", "English")]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("Idioma de la app", "App language"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                Picker(tr("Idioma de la app", "App language"), selection: Binding(
                    get: { Self.languages.first { isChosen($0.0) }?.0 ?? "" },
                    set: { pick($0.isEmpty ? nil : $0) })) {
                    Text(tr("Como el Mac", "Same as Mac")).tag("")
                    Divider()
                    ForEach(Self.languages, id: \.0) { Text($0.1).tag($0.0) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(nextLaunch ? tr("El idioma cambia la próxima vez que abras Dynamic Notch.", "The language changes the next time you open Dynamic Notch.")
                            : tr("Dynamic Notch se vuelve a abrir para cambiar de idioma.", "Dynamic Notch reopens to change the language."))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.4))
                .padding(.horizontal, 4)
        }
    }

    /// "es-MX" set in System Settings counts as Español.
    private func isChosen(_ code: String?) -> Bool {
        guard let chosen else { return code == nil }
        return code.map(chosen.hasPrefix) ?? false
    }

    private func pick(_ code: String?) {
        guard !isChosen(code) else { return }
        chosen = code
        if let code { UserDefaults.standard.set([code], forKey: "AppleLanguages") }
        else { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
        guard Bundle.main.bundleIdentifier != nil else { return } // swift run: applies next launch
        // Quit first, then a helper reopens the app once this copy is gone: two copies at once would fight
        // over the keyboard shortcuts and show two islands.
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", "i=0; while /bin/kill -0 \"$1\" 2>/dev/null; do i=$((i+1)); [ $i -gt 100 ] && exit; sleep 0.1; done; /usr/bin/open \"$2\" || /usr/bin/open -b local.isla",
                            "relaunch", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        do { try helper.run(); NSApp.terminate(nil) } catch { nextLaunch = true }
    }
}

/// Clásico (black), Desenfoque or Cristal.
private struct ThemePicker: View {
    let model: IslandModel

    var body: some View {
        HStack(spacing: 6) {
            pickerChoice(tr("Clásico", "Classic"), on: model.theme == .classic) { model.theme = .classic }
            pickerChoice(tr("Desenfoque", "Blur"), on: model.theme == .blur) { model.theme = .blur }
            pickerChoice(tr("Cristal", "Glass"), on: model.theme == .glass) { model.theme = .glass }
        }
    }
}

/// One option of a segmented row (theme, player style): white when chosen.
private func pickerChoice(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? .black : .white.opacity(0.85))
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(on ? .white : .white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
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

/// The row of sections at the top of Ajustes.
private struct SectionPicker: View {
    @Binding var selection: SettingsSection

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SettingsSection.allCases, id: \.self) { section in
                let selected = section == selection
                Button { selection = section } label: {
                    Text(section.title)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .foregroundStyle(.white.opacity(selected ? 1 : 0.6))
                        .background(.white.opacity(selected ? 0.18 : 0.06), in: Capsule())
                }
                .buttonStyle(PressScale())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.bottom, 2)
    }
}
