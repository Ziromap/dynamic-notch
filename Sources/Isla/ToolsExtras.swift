import AppKit
import CoreImage
import IslaCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Fecha y hora

/// Dates in the app's language, not only the Mac's region.
private let appLocale = Locale(identifier: appLanguage == .spanish ? "es" : "en")

/// Cities for the world clocks: (Spanish name, English name, time zone).
private let worldCities: [(String, String, String)] = [
    ("Ciudad de México", "Mexico City", "America/Mexico_City"), ("Bogotá", "Bogotá", "America/Bogota"),
    ("Lima", "Lima", "America/Lima"), ("Santiago", "Santiago", "America/Santiago"),
    ("Buenos Aires", "Buenos Aires", "America/Argentina/Buenos_Aires"), ("Caracas", "Caracas", "America/Caracas"),
    ("Nueva York", "New York", "America/New_York"), ("Chicago", "Chicago", "America/Chicago"),
    ("Los Ángeles", "Los Angeles", "America/Los_Angeles"), ("São Paulo", "São Paulo", "America/Sao_Paulo"),
    ("Londres", "London", "Europe/London"), ("Madrid", "Madrid", "Europe/Madrid"), ("Berlín", "Berlin", "Europe/Berlin"),
    ("Dubái", "Dubai", "Asia/Dubai"), ("India", "India", "Asia/Kolkata"), ("Shanghái", "Shanghai", "Asia/Shanghai"),
    ("Tokio", "Tokyo", "Asia/Tokyo"), ("Sídney", "Sydney", "Australia/Sydney"), ("UTC", "UTC", "UTC"),
]

struct DatesPane: View {
    @Bindable var tools: ToolsModel
    @FocusState private var focused: Bool
    @AppStorage("worldClocks") private var clocks = "America/New_York,Europe/Madrid,Asia/Tokyo"

    private var math: DateMath { DateMath(dayFirst: appLanguage == .spanish) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            TextField(tr("hoy + 45 días, días hasta 25/12, 1797638551…", "today + 45 days, days until 12/25, 1797638551…"),
                      text: $tools.dateText)
                .textFieldStyle(.plain)
                .font(.system(size: 14, design: .monospaced))
                .foregroundStyle(.white)
                .focused($focused)
                .onAppear { focused = true }
                .accessibilityLabel(tr("Fecha", "Date"))
            Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)
            if tools.dateText.isEmpty {
                examples
            } else if let answer = math.evaluate(tools.dateText) {
                result(answer)
            } else {
                Text(tr("No entiendo esa fecha todavía", "I don't understand that date yet"))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            }
            Spacer(minLength: 0)
            clockRow
        }
        .frame(minHeight: 150)
    }

    private var examples: some View {
        let samples = appLanguage == .spanish
            ? ["hoy + 45 días", "días hasta 25/12", "entre 1/3/2026 y 15/8/2026", "mañana + 2 semanas", "ahora", "1797638551"]
            : ["today + 45 days", "days until 12/25", "between 3/1/2026 and 8/15/2026", "tomorrow + 2 weeks", "now", "1797638551"]
        return VStack(alignment: .leading, spacing: 8) {
            ForEach([Array(samples.prefix(3)), Array(samples.dropFirst(3))], id: \.self) { row in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(row, id: \.self) { sample in
                            Button { tools.dateText = sample } label: {
                                Text(sample).font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.75)).fixedSize()
                                    .padding(.horizontal, 9).frame(height: 21)
                                    .background(.white.opacity(0.08), in: Capsule())
                            }
                            .buttonStyle(PressScale())
                        }
                    }
                }
            }
            Text(tr("Semana \(Calendar.current.component(.weekOfYear, from: .now)) · día \(Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 0) del año",
                    "Week \(Calendar.current.component(.weekOfYear, from: .now)) · day \(Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 0) of the year"))
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).padding(.top, 2)
        }
    }

    @ViewBuilder private func result(_ answer: DateMath.Answer) -> some View {
        switch answer {
        case .date(let date):
            let calendar = Calendar.current
            let hasTime = calendar.component(.hour, from: date) != 0 || calendar.component(.minute, from: date) != 0
            let big = date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(appLocale))
                + (hasTime ? ", " + date.formatted(.dateTime.hour().minute().locale(appLocale)) : "")
            let stamp = String(Int(date.timeIntervalSince1970))
            let days = math.daysBetween(.now, date)
            copyable(big.prefix(1).uppercased() + big.dropFirst(), size: 20)
            HStack(spacing: 9) {
                badge(tr("Timestamp", "Timestamp"), stamp)
                badge("ISO", date.formatted(.iso8601))
            }
            Text(relative(days) + " · " + tr("semana \(calendar.component(.weekOfYear, from: date))",
                                             "week \(calendar.component(.weekOfYear, from: date))"))
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
        case .days(let days), .span(let days):
            let passed: Bool = if case .days = answer { days < 0 } else { false }
            copyable(tr("\(abs(days)) \(abs(days) == 1 ? "día" : "días")", "\(abs(days)) \(abs(days) == 1 ? "day" : "days")"), size: 24)
            Text(breakdown(abs(days)) + (passed ? tr(" · ya pasó", " · already passed") : ""))
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
        }
    }

    private func relative(_ days: Int) -> String {
        switch days {
        case 0: tr("Hoy", "Today")
        case 1: tr("Mañana", "Tomorrow")
        case -1: tr("Ayer", "Yesterday")
        case 2...: tr("En \(days) días", "In \(days) days")
        default: tr("Hace \(-days) días", "\(-days) days ago")
        }
    }

    private func breakdown(_ days: Int) -> String {
        let weeks = days / 7, rest = days % 7
        return tr("\(weeks) semanas y \(rest) días · \(Calculator.format((Double(days) / 30.437 * 10).rounded() / 10)) meses",
                  "\(weeks) weeks and \(rest) days · \(Calculator.format((Double(days) / 30.437 * 10).rounded() / 10)) months")
    }

    private func copyable(_ text: String, size: CGFloat) -> some View {
        Button { tools.copy(text) } label: {
            Text(text).font(.system(size: size, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .buttonStyle(.plain)
        .help(tr("Copiar", "Copy"))
    }

    private func badge(_ label: String, _ value: String) -> some View {
        Button { tools.copy(value) } label: {
            HStack(spacing: 9) {
                Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                Text(value).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white).lineLimit(1)
            }
            .padding(.horizontal, 11).frame(height: 26)
            .background(.white.opacity(tools.copied == value ? 0.16 : 0.09), in: Capsule())
        }
        .buttonStyle(PressScale())
        .help(tr("Copiar", "Copy"))
    }

    // World clocks: they change once a minute, and only while this is on screen.
    private var clockRow: some View {
        let zones = clocks.split(separator: ",").map(String.init).filter { TimeZone(identifier: $0) != nil }
        return TimelineView(.everyMinute) { context in
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 9) {
                ForEach(zones, id: \.self) { id in
                    let zone = TimeZone(identifier: id)!
                    let name = worldCities.first { $0.2 == id }.map { tr($0.0, $0.1) } ?? id
                    HStack(spacing: 6) {
                        Text(name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                        Text(context.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone).locale(appLocale)))
                            .font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10).frame(height: 27)
                    .background(.white.opacity(0.08), in: Capsule())
                    .contextMenu {
                        Button(tr("Quitar", "Remove"), role: .destructive) {
                            clocks = zones.filter { $0 != id }.joined(separator: ",")
                        }
                    }
                }
                if zones.count < 4 {
                    Menu {
                        ForEach(worldCities.filter { !zones.contains($0.2) }, id: \.2) { city in
                            Button(tr(city.0, city.1)) { clocks = (zones + [city.2]).joined(separator: ",") }
                        }
                    } label: {
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .foregroundStyle(.white.opacity(0.6))
                    .help(tr("Añadir una ciudad", "Add a city"))
                }
            } }
        }
    }
}

// MARK: - QR

@MainActor @Observable
final class QRTool {
    enum Style: String, CaseIterable { case square, rounded, dots }
    enum Content: String { case text, wifi }
    enum Editing { case foreground, background }
    /// Share of the code's width the logo takes. Up to 28 %: with H correction (30 % of the data can be
    /// lost) that still scans.
    enum LogoSize: Double, CaseIterable { case small = 0.16, medium = 0.22, large = 0.28 }
    enum LogoShape: String, CaseIterable { case square, rounded, circle }
    /// The modules' color: the chosen one, or taken from the logo (one color or a gradient of two).
    enum Ink: String, CaseIterable { case chosen, logo, gradient }

    var content: Content = .text
    var text = ""
    var network = ""
    /// Only in memory: a Wi-Fi password never touches disk.
    var password = ""
    var style = Style(rawValue: UserDefaults.standard.string(forKey: "qrStyle") ?? "") ?? .rounded {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "qrStyle") }
    }
    var foreground = ColorCode(hex: UserDefaults.standard.string(forKey: "qrForeground") ?? "") ?? ColorCode(hex: "#000000")! {
        didSet { UserDefaults.standard.set(foreground.hex, forKey: "qrForeground") }
    }
    var background = ColorCode(hex: UserDefaults.standard.string(forKey: "qrBackground") ?? "") ?? ColorCode(hex: "#FFFFFF")! {
        didSet { UserDefaults.standard.set(background.hex, forKey: "qrBackground") }
    }
    var editing: Editing?
    var logoSize = LogoSize(rawValue: UserDefaults.standard.double(forKey: "qrLogoSize")) ?? .medium {
        didSet { UserDefaults.standard.set(logoSize.rawValue, forKey: "qrLogoSize") }
    }
    var logoShape = LogoShape(rawValue: UserDefaults.standard.string(forKey: "qrLogoShape") ?? "") ?? .rounded {
        didSet { UserDefaults.standard.set(logoShape.rawValue, forKey: "qrLogoShape") }
    }
    var ink = Ink(rawValue: UserDefaults.standard.string(forKey: "qrInk") ?? "") ?? .chosen {
        didSet { UserDefaults.standard.set(ink.rawValue, forKey: "qrInk") }
    }
    /// The colors the logo gives, worked out once per logo and background.
    @ObservationIgnored private var logoInkCache: (key: String, ink: (ColorCode, ColorCode)?)?
    var logoInk: (ColorCode, ColorCode)? {
        guard let logo else { return nil }
        let key = "\(ObjectIdentifier(logo).hashValue)|\(background.hex)"
        if let logoInkCache, logoInkCache.key == key { return logoInkCache.ink }
        let ink = LogoInk.pick(Self.pixels(of: logo), background: background)
        logoInkCache = (key, ink)
        return ink
    }
    /// What the modules are painted with now: (start, end), the same color twice when solid.
    var paint: (ColorCode, ColorCode) {
        guard let (a, b) = logoInk else { return (foreground, foreground) }
        switch ink {
        case .chosen: return (foreground, foreground)
        case .logo: return (a, a)
        case .gradient: return (a, b)
        }
    }

    /// The logo's opaque pixels, from a 24×24 copy: enough to find its colors.
    private static func pixels(of image: CGImage) -> [ColorCode] {
        let side = 24
        var data = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }
        return stride(from: 0, to: data.count, by: 4).compactMap { i in
            let alpha = Int(data[i + 3])
            guard alpha > 200 else { return nil } // the transparent edges of an icon aren't its colors
            return ColorCode(red: Int(data[i]) * 255 / alpha, green: Int(data[i + 1]) * 255 / alpha, blue: Int(data[i + 2]) * 255 / alpha)
        }
    }

    /// Asks the island to stay open while a panel (Logo…, Guardar…) is up, and lets it go after.
    @ObservationIgnored var hold: ((Bool) -> Void)?
    private(set) var logo: CGImage? = QRTool.loadLogo() {
        didSet { logoInkCache = nil; cache = nil } // a new image can reuse the old one's address
    }

    var payload: String {
        content == .wifi ? (network.isEmpty ? "" : QRPayload.wifi(network: network, password: password)) : text
    }

    /// Light modules on a dark background, or too little contrast: phones may not read it.
    var readable: Bool {
        [paint.0, paint.1].allSatisfy { $0.contrast(with: background) >= 3 && $0.luminance < background.luminance }
    }

    @ObservationIgnored private var cache: (key: String, image: CGImage?)?

    /// Rendered once per change, not on every redraw of the island.
    func image(pixels: Int) -> CGImage? {
        let paint = paint
        let key = "\(payload)|\(pixels)|\(style)|\(paint.0.hex)|\(paint.1.hex)|\(background.hex)|\(logoSize)|\(logoShape)|\(logo.map { ObjectIdentifier($0).hashValue } ?? 0)"
        if let cache, cache.key == key { return cache.image }
        let image = QRRender.image(payload, pixels: pixels, style: style, ink: paint, background: background,
                                   logo: logo.map { ($0, logoSize.rawValue, logoShape) })
        cache = (key, image)
        return image
    }

    // The logo lives in Application Support, shrunk to 256 px: never the original file.
    private static var logoURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Dynamic Notch", isDirectory: true).appendingPathComponent("qr-logo.png")
    }

    private static func loadLogo() -> CGImage? {
        guard let url = logoURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    func chooseLogo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.message = tr("Elige un logo para el centro del código QR", "Choose a logo for the center of the QR code")
        hold?(true)
        NSApp.activate()
        Self.keepBelowIsland(panel)
        panel.begin { [weak self] answer in
            MainActor.assumeIsolated {
                if answer == .OK, let url = panel.url { self?.setLogo(from: url) }
                self?.hold?(false)
            }
        }
    }

    private func setLogo(from url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 256,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary),
              let target = Self.logoURL else { return }
        try? FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let dest = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, image, nil)
            CGImageDestinationFinalize(dest)
        }
        isDemo = false
        logo = image
    }

    /// QA / promo: a logo for this run only (nil: none), never saved over yours.
    func demoLogo(_ url: URL?) {
        logo = url.flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }.flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                        kCGImageSourceThumbnailMaxPixelSize: 256,
                                                        kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
        }
        isDemo = true
    }
    @ObservationIgnored private var isDemo = false

    func removeLogo() {
        logo = nil
        if !isDemo, let url = Self.logoURL { try? FileManager.default.removeItem(at: url) }
    }

    /// The open island sits above other windows: start the panel under it so its top isn't covered.
    private static func keepBelowIsland(_ panel: NSPanel) {
        DispatchQueue.main.async {
            // The island's own window: its height follows the user's setting, on whichever screen it is.
            guard let island = NSApp.windows.first(where: { $0 is IslandPanel && $0.isVisible }),
                  let screen = island.screen, panel.screen == screen || panel.screen == nil else { return }
            let top = island.frame.minY - 8
            guard panel.frame.maxY > top else { return }
            // Never so low that its buttons leave the screen.
            let y = max(top, screen.visibleFrame.minY + panel.frame.height)
            panel.setFrameTopLeftPoint(NSPoint(x: panel.frame.minX, y: y))
        }
    }

    static func png(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    func save() {
        guard let image = image(pixels: 1024), let data = Self.png(image) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "QR.png"
        hold?(true)
        NSApp.activate()
        Self.keepBelowIsland(panel)
        panel.begin { [weak self] answer in
            if answer == .OK, let url = panel.url { try? data.write(to: url) }
            MainActor.assumeIsolated { self?.hold?(false) }
        }
    }
}

enum QRRender {
    static let ciContext = CIContext() // one shared context, not a new one per keystroke
    /// The code's modules, top row first (true = dark), without the quiet border.
    static func matrix(_ text: String, correction: String) -> [[Bool]]? {
        guard !text.isEmpty, let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        let ciContext = Self.ciContext
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue(correction, forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage,
              let cg = ciContext.createCGImage(output, from: output.extent) else { return nil }
        let width = cg.width, height = cg.height
        var pixels = [UInt8](repeating: 255, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        // A bitmap context's first row in memory is the top of the image.
        let rows = (0..<height).map { y in (0..<width).map { x in pixels[y * width + x] < 128 } }
        let trimmed = QRPayload.trimmed(rows)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func image(_ text: String, pixels: Int, style: QRTool.Style, ink: (ColorCode, ColorCode),
                      background: ColorCode, logo: (image: CGImage, size: Double, shape: QRTool.LogoShape)?) -> CGImage? {
        // A logo hides part of the code: the highest error correction (30 %) makes up for it.
        guard let modules = matrix(text, correction: logo == nil ? "M" : "H") else { return nil }
        let count = modules.count, quiet = 4 // the standard's quiet zone
        // Whole pixels per module keep edges crisp; what's left over is split around the code.
        let unit = CGFloat(max(1, pixels / (count + 2 * quiet)))
        let offset = (CGFloat(pixels) - unit * CGFloat(count + 2 * quiet)) / 2
        guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func cg(_ c: ColorCode) -> CGColor {
            CGColor(srgbRed: CGFloat(c.red) / 255, green: CGFloat(c.green) / 255, blue: CGFloat(c.blue) / 255, alpha: 1)
        }
        context.setFillColor(cg(background))
        context.fill(CGRect(x: 0, y: 0, width: pixels, height: pixels))
        context.setFillColor(cg(ink.0))
        // The modules go in a layer of their own, so a gradient can paint just them.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        // Module (row, col) in CG's bottom-left coordinates.
        func rect(_ row: Int, _ col: Int, _ w: Int = 1, _ h: Int = 1) -> CGRect {
            CGRect(x: offset + CGFloat(quiet + col) * unit, y: CGFloat(pixels) - offset - CGFloat(quiet + row + h) * unit,
                   width: CGFloat(w) * unit, height: CGFloat(h) * unit)
        }
        // The logo's square, kept clear of modules.
        // A small code (version 1–2) has few codewords to lose: there the logo stays at 5 modules.
        let logoModules = logo.map { min(Int((Double(count) * $0.size).rounded(.up)), count < 29 ? 5 : .max) | 1 } ?? 0
        let logoStart = (count - logoModules) / 2
        func underLogo(_ r: Int, _ c: Int) -> Bool {
            guard logoModules > 0, (logoStart..<logoStart + logoModules).contains(r),
                  (logoStart..<logoStart + logoModules).contains(c) else { return false }
            guard logo?.shape == .circle else { return true }
            // A round logo: modules come right up to the circle instead of leaving square corners.
            let center = Double(count - 1) / 2, dr = Double(r) - center, dc = Double(c) - center
            return (dr * dr + dc * dc).squareRoot() <= Double(logoModules) / 2 + 0.3
        }
        for r in 0..<count {
            for c in 0..<count where modules[r][c] && !underLogo(r, c) {
                if style != .square, QRPayload.isEye(row: r, col: c, size: count) { continue }
                let box = rect(r, c)
                switch style {
                case .square: context.fill(box.insetBy(dx: -0.25, dy: -0.25)) // no hairlines between modules
                case .rounded: context.addPath(CGPath(roundedRect: box, cornerWidth: unit * 0.35, cornerHeight: unit * 0.35, transform: nil)); context.fillPath()
                case .dots: context.fillEllipse(in: box.insetBy(dx: unit * 0.08, dy: unit * 0.08))
                }
            }
        }
        if style != .square { // rounded eyes: a 7×7 ring and a 3×3 center
            for (r, c) in [(0, 0), (0, count - 7), (count - 7, 0)] {
                let outer = rect(r, c, 7, 7), inner = outer.insetBy(dx: unit, dy: unit)
                let ring = CGMutablePath()
                ring.addRoundedRect(in: outer, cornerWidth: unit * 2.2, cornerHeight: unit * 2.2)
                ring.addRoundedRect(in: inner, cornerWidth: unit * 1.4, cornerHeight: unit * 1.4)
                context.addPath(ring)
                context.fillPath(using: .evenOdd)
                context.addPath(CGPath(roundedRect: rect(r + 2, c + 2, 3, 3), cornerWidth: unit, cornerHeight: unit, transform: nil))
                context.fillPath()
            }
        }
        if ink.0 != ink.1, let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                                     colors: [cg(ink.0), cg(ink.1)] as CFArray, locations: [0, 1]) {
            context.setBlendMode(.sourceIn) // only where a module was drawn
            let code = rect(0, 0, count, count) // corner to corner of the modules, not the quiet border
            context.drawLinearGradient(gradient, start: CGPoint(x: code.minX, y: code.maxY), end: CGPoint(x: code.maxX, y: code.minY),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            context.setBlendMode(.normal)
        }
        context.endTransparencyLayer()
        if let (image, _, shape) = logo {
            let area = rect(logoStart, logoStart, logoModules, logoModules)
            func outline(_ box: CGRect) -> CGPath {
                switch shape {
                case .square: CGPath(rect: box, transform: nil)
                case .rounded: CGPath(roundedRect: box, cornerWidth: box.width * 0.22, cornerHeight: box.width * 0.22, transform: nil)
                case .circle: CGPath(ellipseIn: box, transform: nil)
                }
            }
            context.setFillColor(cg(background))
            context.addPath(outline(area))
            context.fillPath()
            // The picture fills its shape (a circle crops the corners), a little in from the background's edge.
            let box = area.insetBy(dx: unit * 0.6, dy: unit * 0.6)
            let scale = max(box.width / CGFloat(image.width), box.height / CGFloat(image.height))
            let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            context.saveGState()
            context.addPath(outline(box))
            context.clip()
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2,
                                           width: size.width, height: size.height))
            context.restoreGState()
        }
        return context.makeImage()
    }
}

struct QRPane: View {
    let tools: ToolsModel

    var body: some View {
        @Bindable var qr = tools.qr
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 8) {
                preview
                // Under the code they act on, so the options column keeps its height.
                HStack(spacing: 6) {
                    iconAction(tr("Copiar", "Copy"), "doc.on.doc") {
                        if let image = qr.image(pixels: 1024), let png = QRTool.png(image) { tools.copyImage(png) }
                    }
                    iconAction(tr("Guardar…", "Save…"), "square.and.arrow.down") { qr.save() }
                }
                .disabled(qr.image(pixels: 480) == nil)
            }
            .frame(width: 132)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    choice(tr("Texto o enlace", "Text or link"), qr.content == .text) { qr.content = .text }
                    choice("Wi‑Fi", qr.content == .wifi) { qr.content = .wifi }
                }
                if qr.content == .text {
                    field(tr("Escribe o pega un enlace o texto…", "Type or paste a link or text…"), $qr.text)
                } else {
                    field(tr("Nombre de la red", "Network name"), $qr.network)
                    SecureField(tr("Contraseña (no se guarda)", "Password (not saved)"), text: $qr.password)
                        .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(.white)
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }
                HStack(spacing: 7) {
                    ForEach(QRTool.Style.allCases, id: \.self) { style in
                        choice(styleName(style), qr.style == style) { qr.style = style }
                    }
                    if qr.ink == .chosen || qr.logoInk == nil { swatch(qr.foreground, tr("Color", "Color"), .foreground) }
                    swatch(qr.background, tr("Fondo", "Back"), .background)
                }
                if let editing = qr.editing { colorChoices(editing) }
                if qr.logo == nil {
                    action(tr("Logo…", "Logo…"), "photo") { qr.chooseLogo() }
                        .help(tr("Pon tu logo (PNG, JPG…) en el centro", "Put your logo (PNG, JPG…) in the center"))
                } else {
                    HStack(spacing: 9) {
                        Text(tr("Logo", "Logo")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                        ForEach(QRTool.LogoShape.allCases, id: \.self) { shape in
                            iconChoice(shapeIcon(shape), shapeName(shape), qr.logoShape == shape) { qr.logoShape = shape }
                        }
                        Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 14)
                        ForEach(QRTool.LogoSize.allCases, id: \.self) { size in
                            choice(sizeName(size), qr.logoSize == size) { qr.logoSize = size }
                        }
                        iconChoice("xmark", tr("Quitar logo", "Remove logo"), false) { qr.removeLogo() }
                    }
                    if let (a, b) = qr.logoInk {
                        HStack(spacing: 7) {
                            Text(tr("Tinta", "Ink")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                            choice(tr("Elegido", "Chosen"), qr.ink == .chosen) { qr.ink = .chosen }
                            inkChoice(tr("Del logo", "From logo"), [a, a], .logo)
                            inkChoice(tr("Degradado", "Gradient"), [a, b], .gradient)
                        }
                    }
                }
                if !qr.payload.isEmpty, qr.image(pixels: 480) == nil {
                    Label(qr.logo == nil ? tr("Demasiado largo para un código QR", "Too long for a QR code")
                                         : tr("Demasiado largo para llevar logo: quítalo o acorta el texto",
                                              "Too long to carry a logo: remove it or shorten the text"),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.orange)
                } else if !qr.readable {
                    Label(tr("Poco contraste: puede que el teléfono no lo lea", "Low contrast: phones may not read it"),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.orange)
                }
            }
        }
    }

    private var preview: some View {
        let image = tools.qr.image(pixels: 480)
        return ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.06))
            if let image {
                Image(image, scale: 1, label: Text(tr("Código QR", "QR code"))).resizable().interpolation(.high)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                Image(systemName: "qrcode").font(.system(size: 40)).foregroundStyle(.white.opacity(0.2))
            }
        }
        .frame(width: 132, height: 132)
    }

    private func iconAction(_ name: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: icon).labelStyle(.iconOnly).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(maxWidth: .infinity).frame(height: 27)
                .background(.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(PressScale())
        .help(name)
    }

    /// A choice with a preview of the logo's colors.
    private func inkChoice(_ title: String, _ colors: [ColorCode], _ ink: QRTool.Ink) -> some View {
        let on = tools.qr.ink == ink
        return Button { tools.qr.ink = ink } label: {
            HStack(spacing: 6) {
                Circle().fill(LinearGradient(colors: colors.map(ColorsPane.swatch), startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Circle().strokeBorder(.white.opacity(0.3))).frame(width: 12, height: 12)
                Text(title).font(.system(size: 10.5, weight: .semibold)).lineLimit(1).fixedSize()
                    .foregroundStyle(on ? .black : .white.opacity(0.7))
            }
            .padding(.horizontal, 10).frame(height: 27)
            .background(.white.opacity(on ? 0.9 : 0.09), in: Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func shapeIcon(_ shape: QRTool.LogoShape) -> String {
        switch shape {
        case .square: "square"
        case .rounded: "app"
        case .circle: "circle"
        }
    }

    private func iconChoice(_ icon: String, _ name: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? .black : .white.opacity(0.7))
                .frame(width: 34, height: 27)
                .background(.white.opacity(on ? 0.9 : 0.09), in: Capsule())
        }
        .buttonStyle(PressScale())
        .help(name).accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func shapeName(_ shape: QRTool.LogoShape) -> String {
        switch shape {
        case .square: tr("Cuadrado", "Square")
        case .rounded: tr("Redondeado", "Rounded")
        case .circle: tr("Círculo", "Circle")
        }
    }

    private func sizeName(_ size: QRTool.LogoSize) -> String {
        switch size {
        case .small: "S"
        case .medium: "M"
        case .large: "L"
        }
    }

    private func styleName(_ style: QRTool.Style) -> String {
        switch style {
        case .square: tr("Cuadros", "Squares")
        case .rounded: tr("Redondos", "Rounded")
        case .dots: tr("Puntos", "Dots")
        }
    }

    private func field(_ prompt: String, _ text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(.white)
            .padding(.horizontal, 10).frame(height: 26)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    private func choice(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).lineLimit(1).fixedSize()
                .foregroundStyle(on ? .black : .white.opacity(0.7))
                .padding(.horizontal, 10).frame(height: 27)
                .background(.white.opacity(on ? 0.9 : 0.09), in: Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func action(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 10).frame(height: 27)
                .background(.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(PressScale())
    }

    private func swatch(_ color: ColorCode, _ label: String, _ which: QRTool.Editing) -> some View {
        Button { tools.qr.editing = tools.qr.editing == which ? nil : which } label: {
            HStack(spacing: 6) {
                Circle().fill(ColorsPane.swatch(color)).overlay(Circle().strokeBorder(.white.opacity(0.3))).frame(width: 12, height: 12)
                Text(label).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 9).frame(height: 27)
            .background(.white.opacity(tools.qr.editing == which ? 0.2 : 0.09), in: Capsule())
        }
        .buttonStyle(PressScale())
        .help(tr("Elegir entre tus colores guardados", "Choose from your saved colors"))
    }

    /// Black, white and every color picked with the eyedropper.
    private func colorChoices(_ which: QRTool.Editing) -> some View {
        let options = [ColorCode(hex: "#000000")!, ColorCode(hex: "#FFFFFF")!] + tools.colors.colors
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, code in
                    Button {
                        if which == .foreground { tools.qr.foreground = code } else { tools.qr.background = code }
                    } label: {
                        Circle().fill(ColorsPane.swatch(code)).overlay(Circle().strokeBorder(.white.opacity(0.3)))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(PressScale())
                    .help(code.hex)
                    .accessibilityLabel(code.hex)
                }
            }
            .padding(1)
        }
    }
}

// MARK: - Paletas

@MainActor @Observable
final class PaletteStore {
    private(set) var palettes: [Palette] = {
        guard let data = UserDefaults.standard.data(forKey: "palettes") else { return [] }
        if let palettes = try? JSONDecoder().decode([Palette].self, from: data) { return palettes }
        UserDefaults.standard.set(data, forKey: "palettes.unreadable") // kept, not overwritten by the next save
        return []
    }()
    var currentID: UUID?

    var current: Palette? { palettes.first { $0.id == currentID } ?? palettes.first }

    /// Opens the palette built from `color`, or makes one.
    func open(from color: ColorCode) {
        if let existing = palettes.first(where: { $0.steps.contains { $0.isSource && $0.color == color } }) {
            currentID = existing.id
            return
        }
        let palette = Palette(name: tr("Paleta \(palettes.count + 1)", "Palette \(palettes.count + 1)"), from: color)
        palettes.append(palette)
        currentID = palette.id
        save()
    }

    func edit(_ change: (inout Palette) -> Void) {
        guard let id = current?.id, let i = palettes.firstIndex(where: { $0.id == id }) else { return }
        change(&palettes[i])
        save()
    }

    func delete() {
        guard let id = current?.id else { return }
        palettes.removeAll { $0.id == id }
        currentID = palettes.first?.id
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(palettes) { UserDefaults.standard.set(data, forKey: "palettes") }
    }

    /// QA / promo: one sample palette, not saved.
    func demo() {
        let palette = Palette(name: tr("Marca", "Brand"), from: ColorCode(hex: "#0A84FF")!)
        palettes = [palette]
        currentID = palette.id
        palettes[0].toggleDeprecated(950) // straight to memory: edit() would save
    }
}

struct PalettePane: View {
    let tools: ToolsModel
    @State private var name = ""
    @State private var confirmDelete = false

    var body: some View {
        let store = tools.palettes
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Button { tools.showsPalette = false } label: {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7)).frame(width: 26, height: 24)
                        .background(.white.opacity(0.09), in: Capsule())
                }
                .buttonStyle(PressScale())
                .help(tr("Volver a tus colores", "Back to your colors"))
                .accessibilityLabel(tr("Volver", "Back"))
                if let palette = store.current {
                    TextField(tr("Nombre", "Name"), text: $name)
                        .textFieldStyle(.plain).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .frame(maxWidth: 160)
                        .onAppear { name = palette.name }
                        .onChange(of: store.currentID) { name = store.current?.name ?? "" }
                        .onChange(of: name) { if name != store.current?.name { store.edit { $0.name = name } } } // not on load
                    if store.palettes.count > 1 {
                        Menu {
                            ForEach(store.palettes) { p in Button(p.name) { store.currentID = p.id } }
                        } label: { Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold)) }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .foregroundStyle(.white.opacity(0.6))
                        .help(tr("Cambiar de paleta", "Switch palette"))
                    }
                    Spacer(minLength: 0)
                    Menu {
                        Button("CSS") { tools.copy(palette.css) }
                        Button("Tailwind") { tools.copy(palette.tailwind) }
                        Button("SwiftUI") { tools.copy(palette.swiftUI) }
                        Button("JSON") { tools.copy(palette.json) }
                    } label: {
                        Label(tr("Exportar", "Export"), systemImage: "square.and.arrow.up").font(.system(size: 10.5, weight: .semibold))
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .foregroundStyle(.white.opacity(0.8))
                    .help(tr("Copiar la paleta (sin los pasos deprecados)", "Copy the palette (without deprecated steps)"))
                    // Two clicks: the first only asks.
                    Button(confirmDelete ? tr("¿Eliminar?", "Delete?") : tr("Eliminar", "Delete"), role: .destructive) {
                        if confirmDelete { store.delete() }
                        confirmDelete.toggle()
                    }
                    .buttonStyle(.plain).font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(confirmDelete ? .red : .white.opacity(0.45))
                    .onChange(of: store.currentID) { confirmDelete = false }
                }
            }
            if let palette = store.current {
                HStack(spacing: 3) {
                    ForEach(palette.steps, id: \.level) { step in cell(step, palette: palette) }
                }
                Text(tr("Clic: copiar HEX · Clic derecho: añadir un paso, deprecar, usar el color seleccionado o quitar",
                        "Click: copy HEX · Right-click: add a step, deprecate, use the selected color or remove"))
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4)).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                Text(tr("Elige un color en Colores y pulsa «Paleta».", "Choose a color in Colors and click “Palette”."))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    private func cell(_ step: Palette.Step, palette: Palette) -> some View {
        let store = tools.palettes
        let isLast = palette.steps.last?.level == step.level
        return Button { tools.copy(step.color.hex) } label: {
            VStack(spacing: 3) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ColorsPane.swatch(step.color))
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(.white.opacity(step.isSource ? 0.9 : 0.1), lineWidth: step.isSource ? 2 : 1)
                    Text(verbatim: "\(step.level)").font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(step.color.prefersDarkText ? .black.opacity(0.7) : .white.opacity(0.85))
                    if step.deprecated {
                        GeometryReader { box in
                            Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: box.size.width, y: box.size.height)) }
                                .stroke(.white.opacity(0.8), lineWidth: 1.5)
                        }
                    }
                }
                .frame(height: 40)
                Text(step.color.hex.dropFirst()).font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.white.opacity(step.deprecated ? 0.3 : 0.6))
                    .strikethrough(step.deprecated)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .opacity(step.deprecated ? 0.4 : 1)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressScale())
        .help("\(step.level) · \(step.color.hex)" + (step.deprecated ? tr(" · deprecado", " · deprecated") : ""))
        .accessibilityLabel("\(step.level) \(step.color.hex)" + (step.deprecated ? tr(", deprecado", ", deprecated") : ""))
        .contextMenu {
            Button(tr("Copiar \(step.color.hex)", "Copy \(step.color.hex)")) { tools.copy(step.color.hex) }
            if !isLast, let next = palette.steps.first(where: { $0.level > step.level }), next.level - step.level > 1 {
                Button(tr("Añadir un paso después", "Add a step after")) { store.edit { $0.insert(after: step.level) } }
            }
            if let selected = tools.selected ?? tools.colors.colors.first, selected != step.color {
                Button(tr("Usar el color seleccionado (\(selected.hex))", "Use the selected color (\(selected.hex))")) {
                    store.edit { $0.replace(step.level, with: selected) }
                }
            }
            Button(step.deprecated ? tr("Reactivar", "Reactivate") : tr("Deprecar", "Deprecate")) {
                store.edit { $0.toggleDeprecated(step.level) }
            }
            if palette.steps.count > 1 {
                Button(tr("Quitar", "Remove"), role: .destructive) { store.edit { $0.remove(step.level) } }
            }
        }
    }
}
