import AppKit
import IslaCore
import Observation
import SwiftUI

/// Herramientas: a calculator with unit conversions, and a screen color picker that keeps every HEX.
@MainActor @Observable
final class ToolsModel {
    enum Mode: String { case calculator, colors, dates, qr }

    var mode: Mode = .calculator
    var expression = ""
    var dateText = ""
    /// Colores shows the saved colors or the palette being built.
    var showsPalette = false
    let qr = QRTool()
    init() { qr.hold = { [weak self] open in self?.holdForPanel(open) } }
    let palettes = PaletteStore()
    /// Past calculations, newest first; this session only.
    private(set) var history: [(expression: String, result: String)] = []
    private(set) var answer = 0.0
    var remBase: Double = UserDefaults.standard.object(forKey: "calcRemBase") as? Double ?? 16 {
        didSet { UserDefaults.standard.set(remBase, forKey: "calcRemBase") }
    }
    var degrees = UserDefaults.standard.object(forKey: "calcDegrees") as? Bool ?? true {
        didSet { UserDefaults.standard.set(degrees, forKey: "calcDegrees") }
    }

    private(set) var colors = ColorHistory(colors: (UserDefaults.standard.stringArray(forKey: "pickedColors") ?? [])
        .compactMap(ColorCode.init(hex:)))
    var selected: ColorCode?
    /// What was just copied, for a moment's "Copiado".
    private(set) var copied: String?
    @ObservationIgnored private var copiedTask: Task<Void, Never>?
    @ObservationIgnored private var sampler: NSColorSampler?
    /// Told the pasteboard's change count after each copy made here.
    @ObservationIgnored var didCopy: ((Int) -> Void)?
    /// The expression shows a result just kept with =: typing a digit starts a new one.
    @ObservationIgnored private var justCommitted = false
    @ObservationIgnored private var committedText = ""
    /// Picking a color: the island stays open, even with the pointer away, until the pointer comes back
    /// and leaves again.
    private(set) var holdsIsland = false

    // Exchange rates, units per 1 USD. Fetched only when you type a currency or a plain number, at most
    // every 12 hours.
    private(set) var rates = (UserDefaults.standard.dictionary(forKey: "fxRates") as? [String: Double]) ?? [:]
    /// When the source last updated them.
    private(set) var ratesDate = UserDefaults.standard.object(forKey: "fxDate") as? Date
    private(set) var fetchingRates = false
    @ObservationIgnored private var lastRatesAttempt: Date?
    /// When rates last downloaded fine.
    @ObservationIgnored private var ratesFetched = UserDefaults.standard.object(forKey: "fxFetched") as? Date
    /// Told when a pick ends (chosen or cancelled), so the island can decide whether to keep holding.
    @ObservationIgnored var pickEnded: (() -> Void)?

    private var calculator: Calculator {
        Calculator(remBase: remBase, angle: degrees ? .degrees : .radians, answer: answer, rates: rates,
                   local: Locale.current.currency?.identifier)
    }

    /// The live result as you type; nil while the expression is empty or incomplete.
    var result: Calculator.Result? {
        expression.trimmingCharacters(in: .whitespaces).isEmpty ? nil : try? calculator.evaluate(expression)
    }

    func text(of result: Calculator.Result) -> String {
        guard let unit = result.unit else { return Calculator.format(result.value) }
        // Conversions read better rounded: money to cents, other units to 4 decimals; tiny values keep
        // 6 significant digits instead of becoming 0.
        let places = rates[unit] != nil ? 100.0 : 10_000.0
        let rounded = (result.value * places).rounded() / places
        let value = abs(result.value) * places < 100 ? Double(String(format: "%.6g", result.value)) ?? result.value : rounded
        return rates[unit] != nil ? Self.money(Calculator.format(value), unit) : Calculator.format(value) + " " + unit
    }

    /// An amount the way it's written where you live: "$10" and "C$367.56" with a Nicaraguan region.
    /// The code ("367.56 MXN") when the sign is ambiguous, as "$" is for pesos and dollars.
    static func money(_ amount: String, _ code: String) -> String {
        let local = Locale.current.currency?.identifier
        let localSign = Locale.current.currencySymbol
        let sign: String? = switch code {
        case local where localSign != nil && localSign != code && (localSign != "$" || code == "USD"): localSign
        case "USD" where localSign != "$" || local == "USD": "$"
        case "EUR": "€"
        default: nil
        }
        guard let sign else { return amount + " " + code }
        return amount.hasPrefix("-") ? "-" + sign + amount.dropFirst() : sign + amount
    }

    /// A shown amount back as the calculator reads it, same digits: "C$367.56" → "367.56 NIO".
    static func plain(_ shown: String, _ code: String) -> String {
        let digits = shown.filter { $0.isNumber || $0 == "." || $0 == "-" || $0 == "e" || $0 == "+" }
        return digits + " " + code
    }

    /// Whether the expression is a programmer's (hex, binary, octal or bitwise), so other bases matter.
    var isBitwise: Bool {
        let text = expression.lowercased()
        return ["0x", "0b", "0o", "&", "|", "xor", "<<", ">>", "~"].contains { text.contains($0) }
    }

    /// Whether the expression uses angles, so degrees or radians matters.
    var usesAngles: Bool {
        ["sin", "cos", "tan"].contains { expression.lowercased().contains($0) }
    }

    /// Whether px, rem or em show (typed, or as a plain number's chips), so the rem size matters.
    var usesRem: Bool {
        let text = expression.lowercased()
        return ["px", "rem", "em"].contains { text.contains($0) } || !isBitwise && result.map { $0.unit == nil } ?? false
    }

    /// The same result another way: px ⇄ rem, or a whole number in hex, binary and octal.
    func extras(of result: Calculator.Result) -> String? {
        switch result.unit {
        case "px": (try? calculator.evaluate("\(result.value)px to rem")).map(text(of:))
        case "rem", "em": (try? calculator.evaluate("\(result.value)rem to px")).map(text(of:))
        case nil: isBitwise ? Calculator.bases(result.value)?.joined(separator: "  ·  ") : nil
        default: nil
        }
    }

    /// A plain number read other ways, short enough for a chip each: "10px = 0.625rem", "$10 = 367.56 NIO".
    func conversions(of result: Calculator.Result) -> [String] {
        guard result.unit == nil, !isBitwise else { return [] }
        let n = Calculator.format(result.value)
        let local = Locale.current.currency?.identifier ?? "EUR"
        let other = local == "USD" ? "EUR" : local
        func value(_ expression: String, places: Double) -> String? {
            // Small values keep 3 significant digits instead of becoming 0 ("10 COP = $0.00251").
            (try? calculator.evaluate(expression)).map { abs($0.value) * places < 100
                ? Calculator.format(Double(String(format: "%.3g", $0.value)) ?? $0.value)
                : Calculator.format(($0.value * places).rounded() / places) }
        }
        return [value("\(n)px to rem", places: 10_000).map { "\(n)px = \($0)rem" },
                value("\(n)rem to px", places: 100).map { "\(n)rem = \($0)px" },
                value("\(n) USD to \(other)", places: 100).map { "\(Self.money(n, "USD")) = \(Self.money($0, other))" },
                value("\(n) \(other) to USD", places: 100).map { "\(Self.money(n, other)) = \(Self.money($0, "USD"))" }].compactMap { $0 }
    }

    /// = / Return: keeps the result as `ans` and in the history, and leaves it ready to keep calculating.
    func commit() {
        guard let result else { return }
        let text = text(of: result)
        justCommitted = true
        answer = result.value
        // Kept as something the calculator reads back: "367.56 NIO", not "C$367.56".
        let kept = result.unit.map { rates[$0] != nil ? Self.plain(text, $0) : text }
            ?? Calculator.format(result.value)
        guard history.first?.expression != expression, expression != kept else { return } // Return twice: once
        history.insert((expression, text), at: 0)
        if history.count > 20 { history.removeLast() }
        committedText = kept
        expression = committedText
    }

    /// The expression changed (typed in the field, or a key): editing a kept result continues from it.
    func typed() {
        if expression != committedText { justCommitted = false }
        fetchRatesIfNeeded()
    }

    /// Typed a currency, but there are no rates to use (offline).
    var missingRates: Bool { rates.isEmpty && !fetchingRates && mentionsCurrency() }

    /// Whether the expression names a currency ("usd", "€", "C$", "córdobas").
    func mentionsCurrency() -> Bool { calculator.mentionsCurrency(in: expression) }

    /// No result because of a word: the currencies it may have meant ("NIIO" → NIO).
    var suggestions: [Calculator.Suggestion] { result == nil ? calculator.suggestions(for: expression) : [] }

    /// The word that can't be read, once it no longer looks half typed.
    var unknownWord: String? {
        guard result == nil, let word = calculator.unknownWord(in: expression), word.count > 2,
              !calculator.isStillTyping(word, in: expression) else { return nil }
        return word
    }

    private func fetchRatesIfNeeded() {
        let old = ratesFetched.map { Date().timeIntervalSince($0) > 12 * 3600 } ?? true
        let retry = lastRatesAttempt.map { Date().timeIntervalSince($0) > 60 } ?? true // a failed try waits a minute
        guard !fetchingRates, old, retry, mentionsCurrency() || result?.unit == nil && result != nil else { return }
        fetchingRates = true
        lastRatesAttempt = Date()
        Task { [weak self] in
            let fetched = await Self.downloadRates()
            guard let self else { return }
            self.fetchingRates = false
            guard let fetched else { return }
            self.rates = fetched.rates
            self.ratesDate = fetched.date
            self.ratesFetched = Date()
            UserDefaults.standard.set(self.ratesFetched, forKey: "fxFetched")
            UserDefaults.standard.set(fetched.rates, forKey: "fxRates")
            UserDefaults.standard.set(fetched.date, forKey: "fxDate")
        }
    }

    private nonisolated static let ratesSession = URLSession(configuration: .ephemeral)

    /// ExchangeRate-API's open endpoint (no key, no account; attribution shown under a currency result).
    private nonisolated static func downloadRates() async -> (rates: [String: Double], date: Date)? {
        let url = URL(string: "https://open.er-api.com/v6/latest/USD")!
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("DynamicNotch", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await ratesSession.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["result"] as? String == "success",
              let raw = json["rates"] as? [String: Any] else { return nil }
        // Untrusted input: only three-letter codes with a positive, finite rate.
        var rates: [String: Double] = [:]
        for (code, value) in raw {
            if let rate = (value as? NSNumber)?.doubleValue, rate.isFinite, rate > 0,
               code.count == 3, code.allSatisfy({ $0.isUppercase && $0.isASCII }) { rates[code] = rate }
        }
        guard rates["USD"] != nil, rates.count > 10 else { return nil }
        let seconds = (json["time_last_update_unix"] as? NSNumber)?.doubleValue
        return (rates, seconds.map { Date(timeIntervalSince1970: $0) } ?? Date())
    }

    func key(_ key: String) {
        if justCommitted, key.first?.isNumber == true || key == "." { expression = "" }
        justCommitted = false
        switch key {
        case "C": expression = ""
        case "⌫": if !expression.isEmpty { expression.removeLast() }
        case "=": commit()
        case "ans" where expression.last.map { $0.isNumber || $0.isLetter || $0 == ")" } == true:
            expression += "×ans" // right after a result: multiply by it
        default: expression += key
        }
    }

    // MARK: Colors

    /// The system loupe (no screen-recording permission needed): the picked color is kept and its HEX copied.
    func pickColor() {
        guard sampler == nil else { return } // already showing
        holdsIsland = true
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { [weak self] color in
            let code = color?.usingColorSpace(.sRGB).map {
                ColorCode(red: Double($0.redComponent), green: Double($0.greenComponent), blue: Double($0.blueComponent))
            }
            Task { @MainActor in
                guard let self else { return }
                self.sampler = nil
                defer { self.pickEnded?() }
                guard let code else { return }
                self.add(code)
                self.copy(code.hex)
            }
        }
    }

    /// The pointer is back on the island: leaving it now closes it as usual.
    func pointerEntered() { if sampler == nil, panels == 0 { holdsIsland = false } }

    /// Panels up (Logo…, Guardar…; both can be): the island stays open like it does for the eyedropper.
    @ObservationIgnored private var panels = 0
    func holdForPanel(_ open: Bool) {
        panels = max(0, panels + (open ? 1 : -1))
        if open { holdsIsland = true } else if panels == 0 { pickEnded?() }
    }
    func releaseIsland() { holdsIsland = false }

    func add(_ color: ColorCode, save: Bool = true) {
        colors.add(color)
        selected = color
        mode = .colors
        if save { saveColors() }
    }

    func remove(_ color: ColorCode) {
        colors.remove(color)
        if selected == color { selected = colors.colors.first }
        saveColors()
    }

    func clearColors() {
        colors.clear()
        selected = nil
        saveColors()
    }

    private func saveColors() { UserDefaults.standard.set(colors.colors.map(\.hex), forKey: "pickedColors") }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        didCopy?(NSPasteboard.general.changeCount)
        copied = text
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.copied = nil
        }
    }

    /// A PNG on the pasteboard (the QR code), kept out of Portapapeles like the texts.
    func copyImage(_ png: Data) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        didCopy?(NSPasteboard.general.changeCount)
        copied = tr("imagen", "image")
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.copied = nil
        }
    }

    /// QA / promo: sample state, nothing saved.
    func demo(_ mode: Mode, result: Bool = false) {
        self.mode = mode
        switch mode {
        case .dates: dateText = result ? tr("hoy + 45 días", "today + 45 days") : ""; return
        case .qr:
            qr.text = "https://github.com/Ziromap/dynamic-notch"
            qr.demoLogo(ProcessInfo.processInfo.environment["ISLA_QR_LOGO"].map { URL(fileURLWithPath: $0) })
            return
        default: break
        }
        if mode == .colors {
            if result { palettes.demo(); showsPalette = true }
            colors = ColorHistory(colors: []) // in memory only: not the ones you picked
            for hex in ["#1C1C1E", "#FF375F", "#FFD60A", "#30D158", "#64D2FF", "#BF5AF2", "#0A84FF"] {
                add(ColorCode(hex: hex)!, save: false)
            }
        } else {
            if ProcessInfo.processInfo.environment["ISLA_TOOLS"] == "number" { expression = "10"; return } // saved rates only
            if let text = QA.env["ISLA_EXPRESSION"] { expression = text; return }
            guard result else { return } // the examples
            for sample in ["1440px to rem", "0xFF & 0x3C", "200 + 15%"] {
                expression = sample
                commit()
            }
            expression = tr("70 kilos a libras", "70 kg to lb")
        }
    }
}

struct ToolsWidget: View {
    let tools: ToolsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                modeButton(.calculator, tr("Calculadora", "Calculator"), "plus.forwardslash.minus")
                modeButton(.colors, tr("Colores", "Colors"), "eyedropper.halffull")
                modeButton(.dates, tr("Fecha", "Date"), "calendar.badge.clock")
                modeButton(.qr, "QR", "qrcode")
                Spacer()
                if let copied = tools.copied {
                    Label(tr("Copiado \(copied)", "Copied \(copied)"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
                        .lineLimit(1).transition(.opacity)
                }
            }
            Group {
                switch tools.mode {
                case .calculator: CalculatorPane(tools: tools)
                case .colors:
                    if tools.showsPalette { PalettePane(tools: tools) } else { ColorsPane(tools: tools) }
                case .dates: DatesPane(tools: tools)
                case .qr: QRPane(tools: tools)
                }
            }
            .transition(.blurSwap(reduceMotion: reduceMotion))
        }
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.86), value: tools.mode)
        .animation(.easeOut(duration: 0.2), value: tools.copied)
    }

    private func modeButton(_ mode: ToolsModel.Mode, _ title: String, _ icon: String) -> some View {
        let on = tools.mode == mode
        return Button { tools.mode = mode } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(on ? .black : .white.opacity(0.7))
                .padding(.horizontal, 10).frame(height: 26)
                .background(.white.opacity(on ? 0.92 : 0.1), in: Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct CalculatorPane: View {
    @Bindable var tools: ToolsModel
    @FocusState private var focused: Bool
    @AppStorage("calcKeypad") private var keypad = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let keys = [["C", "(", ")", "÷"], ["7", "8", "9", "×"], ["4", "5", "6", "−"],
                        ["1", "2", "3", "+"], ["0", ".", "⌫", "="]]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 9) {
                TextField(tr("Escribe una operación o conversión…", "Type a calculation or conversion…"), text: $tools.expression)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundStyle(.white)
                    .focused($focused)
                    .onSubmit { tools.commit() }
                    .onChange(of: tools.expression) { tools.typed() }
                    .onAppear { focused = true }
                    .accessibilityLabel(tr("Operación", "Expression"))
                Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)
                if tools.expression.isEmpty {
                    Examples(tools: tools)
                } else {
                    results
                }
                Spacer(minLength: 0)
                HStack(spacing: 9) { // only the settings that change the result in view
                    if tools.usesAngles {
                        pill(tools.degrees ? "DEG" : "RAD") { tools.degrees.toggle() }
                            .help(tr("Ángulos en grados o radianes", "Angles in degrees or radians"))
                    }
                    if tools.usesRem {
                        pill("1rem = \(Calculator.format(tools.remBase))px") {
                            let bases: [Double] = [16, 18, 20, 10, 12, 14]
                            tools.remBase = bases[((bases.firstIndex(of: tools.remBase) ?? -1) + 1) % bases.count]
                        }
                        .help(tr("Tamaño base para rem y em", "Base size for rem and em"))
                    }
                    if !tools.history.isEmpty { pill("ans") { tools.key("ans") } }
                    Spacer(minLength: 0)
                    Button { keypad.toggle() } label: {
                        Image(systemName: keypad ? "keyboard.chevron.compact.down" : "keyboard")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(keypad ? 0.9 : 0.6))
                            .frame(width: 34, height: 22)
                            .background(.white.opacity(keypad ? 0.2 : 0.1), in: Capsule())
                    }
                    .buttonStyle(PressScale())
                    .help(keypad ? tr("Ocultar el teclado", "Hide the keypad") : tr("Mostrar el teclado", "Show the keypad"))
                    .accessibilityLabel(tr("Teclado", "Keypad"))
                    .accessibilityAddTraits(keypad ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if keypad {
                keypadGrid.transition(.blurSwap(reduceMotion: reduceMotion))
            }
        }
        .frame(minHeight: 150)
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.86), value: keypad)
    }

    private func chips(_ list: [String]) -> some View {
        HStack(spacing: 6) {
            ForEach(list, id: \.self) { line in
                Button { tools.copy(String(line.split(separator: "=").last ?? "").trimmingCharacters(in: .whitespaces)) } label: {
                    Text(line).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1).fixedSize().padding(.horizontal, 8).frame(height: 20)
                        .background(.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(PressScale())
                .help(tr("Copiar", "Copy"))
            }
        }
    }

    @ViewBuilder private var results: some View {
        let result = tools.result
        let suggestions = tools.suggestions
        Button { if let result { tools.copy(tools.text(of: result)) } } label: {
            Text(result.map { "= " + tools.text(of: $0) }
                 ?? (tools.fetchingRates ? tr("Buscando tasas de cambio…", "Getting exchange rates…")
                     : tools.missingRates ? tr("Sin tasas de cambio: revisa tu conexión", "No exchange rates: check your connection")
                     : !suggestions.isEmpty ? tr("¿Qué moneda quisiste decir?", "Which currency did you mean?")
                     : tools.unknownWord.map { tr("No reconozco «\($0)»", "“\($0)” isn’t a unit or currency I know") } ?? " "))
                .font(.system(size: result == nil ? 13 : 24, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(result == nil ? 0.5 : 1))
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .buttonStyle(.plain)
        .help(tr("Copiar el resultado", "Copy the result"))
        if !suggestions.isEmpty {
            HStack(spacing: 6) {
                ForEach(suggestions, id: \.code) { suggestion in
                    let name = Locale.current.localizedString(forCurrencyCode: suggestion.code) ?? suggestion.code
                    Button { tools.expression = suggestion.expression } label: {
                        Text(suggestions.count > 2 ? suggestion.code : "\(suggestion.code) · \(name)")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1).padding(.horizontal, 10).frame(height: 24)
                            .background(.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(PressScale())
                    .help(name)
                    .accessibilityLabel(tr("Usar \(name)", "Use \(name)"))
                }
            }
        }
        if let result, let code = result.unit, tools.rates[code] != nil {
            HStack(spacing: 9) {
                Text(tools.ratesDate.map { tr("Tasa del \($0.formatted(date: .abbreviated, time: .omitted)) ·",
                                              "Rate from \($0.formatted(date: .abbreviated, time: .omitted)) ·") } ?? "")
                Link("ExchangeRate-API", destination: URL(string: "https://www.exchangerate-api.com")!)
            }
            .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)).tint(.white.opacity(0.6))
        } else {
            if let result, case let list = tools.conversions(of: result), !list.isEmpty {
                // One row when it fits; two (beside the keypad, or long numbers) when it doesn't.
                ViewThatFits(in: .horizontal) {
                    chips(list)
                    VStack(alignment: .leading, spacing: 6) {
                        chips(Array(list.prefix(2)))
                        chips(Array(list.dropFirst(2)))
                    }
                }
            }
            if let extras = result.flatMap(tools.extras(of:)) {
                Text(extras)
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
            }
            if let result, tools.conversions(of: result).count > 2 { // ExchangeRate-API asks to be credited
                Link(tr("Tasas: ExchangeRate-API", "Rates: ExchangeRate-API"), destination: URL(string: "https://www.exchangerate-api.com")!)
                    .font(.system(size: 10)).tint(.white.opacity(0.45))
            }
        }
        ForEach(Array(tools.history.prefix(3).enumerated()), id: \.offset) { _, entry in
            Button { tools.expression = entry.expression } label: {
                HStack {
                    Text(entry.expression).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(entry.result).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
                .font(.system(size: 11, design: .monospaced))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tr("Volver a usar", "Use again"))
        }
    }

    private var keypadGrid: some View {
        Grid(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(keys, id: \.self) { row in
                GridRow {
                    ForEach(row, id: \.self) { key in
                        Button { tools.key(key) } label: {
                            Text(key).font(.system(size: 14, weight: .medium, design: .rounded))
                                .foregroundStyle(key == "=" ? .black : .white)
                                .frame(width: 34, height: 26)
                                .background(key == "=" ? .white.opacity(0.92) : .white.opacity("÷×−+C()⌫".contains(key) ? 0.16 : 0.08),
                                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityLabel(key == "C" ? tr("Borrar", "Clear") : key == "⌫" ? tr("Borrar uno", "Delete") : key)
                    }
                }
            }
        }
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, 11).frame(height: 26)
                .background(.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(PressScale())
    }
}

/// With nothing typed: what the calculator understands, each example one click away.
private struct Examples: View {
    let tools: ToolsModel

    private var rows: [(String, [String])] {
        let to = tr("a", "to")
        return [
            (tr("Básicas", "Basic"), ["2+2×3", "200 + 15%", "√16", "sin(30)", "log(1000)", "5!"]),
            (tr("Código y CSS", "Code & CSS"), ["0xFF & 0x3C", "1 << 8", "24px \(to) rem", "12pt \(to) px"]),
            (tr("Unidades", "Units"), [tr("70 kilos a libras", "70 kg to lb"), tr("1,80 m a pies", "6 ft to cm"),
                                       "25 °C \(to) F", "500 kcal \(to) kJ"]),
            (tr("Divisas", "Currency"), [tr("C$500 a dólares", "$100 to euros"), "100 USD \(to) EUR", "50 € \(to) MXN"]),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows, id: \.0) { title, samples in
                HStack(spacing: 10) {
                    Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                        .frame(width: 78, alignment: .leading)
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 7) { ForEach(samples, id: \.self) { sample in
                        Button { tools.expression = sample } label: {
                            Text(sample).font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.75)).lineLimit(1).fixedSize()
                                .padding(.horizontal, 9).frame(height: 21)
                                .background(.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(PressScale())
                        .help(tr("Probar", "Try it"))
                    } } }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Ejemplos", "Examples"))
    }
}

struct ColorsPane: View {
    let tools: ToolsModel

    var body: some View {
        let color = tools.selected ?? tools.colors.colors.first
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Button { tools.pickColor() } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(color.map(Self.swatch) ?? .white.opacity(0.08))
                        RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.15))
                        VStack(spacing: 5) {
                            Image(systemName: "eyedropper").font(.system(size: 18, weight: .semibold))
                            Text(tr("Tomar color", "Pick color")).font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(color?.prefersDarkText == true ? .black.opacity(0.75) : .white.opacity(0.85))
                    }
                    .frame(width: 88, height: 88)
                }
                .buttonStyle(PressScale())
                .help(tr("Toma un color de cualquier parte de la pantalla; su HEX se copia solo",
                         "Pick a color anywhere on screen; its HEX is copied for you"))
                if let color {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 9) { badge("HEX", color.hex); badge("RGB", color.rgb) }
                        HStack(spacing: 9) { badge("HSL", color.hsl) }
                        HStack(spacing: 9) { badge("SwiftUI", color.swiftUI) }
                    }
                } else {
                    Text(tr("Toca el cuentagotas y elige un color en la pantalla. Cada color queda guardado aquí con su HEX.",
                            "Click the eyedropper and choose a color on screen. Every color is kept here with its HEX."))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
            }
            if !tools.colors.colors.isEmpty {
                HStack(spacing: 9) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(tools.colors.colors, id: \.self) { code in
                                Button { tools.selected = code } label: {
                                    Circle().fill(Self.swatch(code))
                                        .overlay(Circle().strokeBorder(.white.opacity(code == color ? 0.9 : 0.15),
                                                                       lineWidth: code == color ? 2 : 1))
                                        .frame(width: 22, height: 22)
                                }
                                .buttonStyle(PressScale())
                                .help(code.hex)
                                .accessibilityAddTraits(code == color ? .isSelected : [])
                                .accessibilityLabel(code.hex)
                                .contextMenu {
                                    Button(tr("Copiar \(code.hex)", "Copy \(code.hex)")) { tools.copy(code.hex) }
                                    Button(tr("Quitar", "Remove"), role: .destructive) { tools.remove(code) }
                                }
                            }
                        }
                        .padding(2)
                    }
                    if let color {
                        Button { tools.palettes.open(from: color); tools.showsPalette = true } label: {
                            Label(tr("Paleta", "Palette"), systemImage: "swatchpalette")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                                .padding(.horizontal, 11).frame(height: 26)
                                .background(.white.opacity(0.92), in: Capsule())
                        }
                        .buttonStyle(PressScale())
                        .help(tr("Crear una paleta 50–1000 a partir de este color", "Build a 50–1000 palette from this color"))
                    }
                    Button(tr("Borrar", "Clear")) { tools.clearColors() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                }
            }
        }
    }

    /// A format as a badge: its name, the value, and a click copies it.
    private func badge(_ label: String, _ value: String) -> some View {
        let done = tools.copied == value
        return Button { tools.copy(value) } label: {
            HStack(spacing: 9) {
                Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                Text(value).font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(.white)
                    .lineLimit(1)
                Image(systemName: done ? "checkmark" : "doc.on.doc").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(done ? .green : .white.opacity(0.4))
            }
            .padding(.horizontal, 10).frame(height: 27)
            .background(.white.opacity(done ? 0.16 : 0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .help(tr("Copiar \(label)", "Copy \(label)"))
        .accessibilityLabel("\(label) \(value)")
    }

    static func swatch(_ code: ColorCode) -> Color {
        Color(.sRGB, red: Double(code.red) / 255, green: Double(code.green) / 255, blue: Double(code.blue) / 255)
    }
}
