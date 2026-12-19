import Foundation

/// OKLCH: lightness 0…1, chroma, hue in degrees. Even steps in L look even to the eye, unlike HSL.
public struct OKLCH: Equatable, Sendable {
    public var l: Double, c: Double, h: Double

    public init(l: Double, c: Double, h: Double) { (self.l, self.c, self.h) = (l, c, h) }

    public init(_ color: ColorCode) {
        func lin(_ v: Int) -> Double { let c = Double(v) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let r = lin(color.red), g = lin(color.green), b = lin(color.blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        self.init(l: L, c: hypot(A, B), h: (atan2(B, A) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360))
    }

    /// Linear sRGB, unclamped (outside 0…1 means outside sRGB).
    func linearRGB() -> (Double, Double, Double) {
        let A = c * cos(h * .pi / 180), B = c * sin(h * .pi / 180)
        let l = pow(self.l + 0.3963377774 * A + 0.2158037573 * B, 3)
        let m = pow(self.l - 0.1055613458 * A - 0.0638541728 * B, 3)
        let s = pow(self.l - 0.0894841775 * A - 1.2914855480 * B, 3)
        return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    }

    /// The nearest sRGB color, lowering chroma (not lightness or hue) until it fits.
    public var color: ColorCode {
        var probe = self
        probe.l = min(1, max(0, probe.l))
        for _ in 0..<40 {
            let (r, g, b) = probe.linearRGB()
            if [r, g, b].allSatisfy({ (-0.0005...1.0005).contains($0) }) { break }
            probe.c *= 0.92
        }
        func enc(_ v: Double) -> Double {
            let v = min(1, max(0, v))
            return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        let (r, g, b) = probe.linearRGB()
        return ColorCode(red: enc(r), green: enc(g), blue: enc(b))
    }
}

/// A color scale like 50…1000, built from one color, that you can then edit.
public struct Palette: Codable, Equatable, Identifiable, Sendable {
    public struct Step: Codable, Equatable, Sendable {
        public var level: Int
        public var color: ColorCode
        /// Kept, but left out of exports.
        public var deprecated = false
        /// The color it was built from.
        public var isSource = false

        public init(level: Int, color: ColorCode, deprecated: Bool = false, isSource: Bool = false) {
            (self.level, self.color, self.deprecated, self.isSource) = (level, color, deprecated, isSource)
        }
    }

    public var id = UUID()
    public var name: String
    public var steps: [Step]

    /// Steps and the lightness each aims for.
    public static let levels: [(Int, Double)] = [
        (50, 0.975), (100, 0.945), (200, 0.89), (300, 0.815), (400, 0.725), (500, 0.635),
        (600, 0.55), (700, 0.47), (800, 0.39), (900, 0.315), (950, 0.245), (1000, 0.18),
    ]

    public init(name: String, steps: [Step]) {
        self.name = name
        self.steps = steps.sorted { $0.level < $1.level }
    }

    /// The scale around `source`, which sits unchanged on the step whose lightness is closest to its own.
    public init(name: String, from source: ColorCode) {
        let base = OKLCH(source)
        let anchor = Self.levels.min { abs($0.1 - base.l) < abs($1.1 - base.l) }!
        // Shift the whole curve so the anchor step lands exactly on the source, fading out toward the ends.
        let shift = base.l - anchor.1
        let steps = Self.levels.map { level, target -> Step in
            if level == anchor.0 { return Step(level: level, color: source, isSource: true) }
            let weight = 1 - min(1, abs(target - anchor.1) / 0.5)
            let l = target + shift * weight
            // Less chroma near white and black, where strong color can't exist anyway.
            let c = base.c * min(1.15, pow(sin(.pi * l), 0.9) / max(0.25, pow(sin(.pi * base.l), 0.9)))
            return Step(level: level, color: OKLCH(l: l, c: c, h: base.h).color)
        }
        self.init(name: name, steps: steps)
    }

    /// A step halfway between `level` and the one after it (e.g. 150 between 100 and 200), its color
    /// halfway in OKLCH. nil if it's the last step or there's no whole level between them.
    @discardableResult
    public mutating func insert(after level: Int) -> Int? {
        guard let i = steps.firstIndex(where: { $0.level == level }), i + 1 < steps.count else { return nil }
        let a = steps[i], b = steps[i + 1]
        let middle = (a.level + b.level) / 2
        guard middle != a.level, middle != b.level else { return nil }
        let x = OKLCH(a.color), y = OKLCH(b.color)
        var dh = y.h - x.h
        if dh > 180 { dh -= 360 } else if dh < -180 { dh += 360 }
        let mid = OKLCH(l: (x.l + y.l) / 2, c: (x.c + y.c) / 2, h: (x.h + dh / 2 + 360).truncatingRemainder(dividingBy: 360))
        steps.insert(Step(level: middle, color: mid.color), at: i + 1)
        return middle
    }

    public mutating func toggleDeprecated(_ level: Int) {
        if let i = steps.firstIndex(where: { $0.level == level }) { steps[i].deprecated.toggle() }
    }

    /// The last step stays: an empty palette couldn't grow back.
    public mutating func remove(_ level: Int) { if steps.count > 1 { steps.removeAll { $0.level == level } } }

    public mutating func replace(_ level: Int, with color: ColorCode) {
        if let i = steps.firstIndex(where: { $0.level == level }) { steps[i].color = color; steps[i].isSource = false }
    }

    // MARK: Export (deprecated steps left out)

    var active: [Step] { steps.filter { !$0.deprecated } }

    /// "marca", "brand-blue": a safe identifier from the name.
    public var slug: String {
        let folded = name.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        let words = folded.split { !($0.isLetter || $0.isNumber) }
        return words.isEmpty ? "color" : words.joined(separator: "-")
    }

    public var css: String {
        ":root {\n" + active.map { "  --\(slug)-\($0.level): \($0.color.hex);" }.joined(separator: "\n") + "\n}"
    }

    public var tailwind: String {
        "'\(slug)': {\n" + active.map { "  \($0.level): '\($0.color.hex)'," }.joined(separator: "\n") + "\n}"
    }

    public var swiftUI: String {
        let base = slug.split(separator: "-").enumerated()
            .map { $0.offset == 0 ? String($0.element) : $0.element.capitalized }.joined()
        var name = base.first?.isNumber == true ? "c" + base : base
        if name.last?.isNumber == true { name += "_" } // "paleta1_50", not "paleta150"
        return "extension Color {\n" + active.map {
            "    static let \(name)\($0.level) = \($0.color.swiftUI)"
        }.joined(separator: "\n") + "\n}"
    }

    public var json: String {
        "{\n" + active.map { "  \"\($0.level)\": \"\($0.color.hex)\"" }.joined(separator: ",\n") + "\n}"
    }
}

/// What a QR code says.
public enum QRPayload {
    /// The standard Wi-Fi join code (phones offer to connect when they scan it).
    public static func wifi(network: String, password: String, hidden: Bool = false) -> String {
        func escape(_ text: String) -> String {
            var out = ""
            for ch in text { if "\\;,:\"".contains(ch) { out.append("\\") }; out.append(ch) }
            return out
        }
        let security = password.isEmpty ? "nopass" : "WPA"
        return "WIFI:T:\(security);S:\(escape(network));" + (password.isEmpty ? "" : "P:\(escape(password));")
            + (hidden ? "H:true;" : "") + ";"
    }

    /// The dark modules without the quiet border, from rows of pixels (true = dark).
    public static func trimmed(_ rows: [[Bool]]) -> [[Bool]] {
        guard let top = rows.firstIndex(where: { $0.contains(true) }),
              let bottom = rows.lastIndex(where: { $0.contains(true) }) else { return [] }
        let cols = rows[top...bottom]
        let left = cols.compactMap { $0.firstIndex(of: true) }.min() ?? 0
        let right = cols.compactMap { $0.lastIndex(of: true) }.max() ?? 0
        return cols.map { Array($0[left...right]) }
    }

    /// Whether module (row, col) belongs to one of the three 7×7 corner eyes.
    public static func isEye(row: Int, col: Int, size: Int) -> Bool {
        (row < 7 && col < 7) || (row < 7 && col >= size - 7) || (row >= size - 7 && col < 7)
    }
}

/// The QR's ink taken from a logo: its most colorful hue and a second one for a gradient,
/// darkened until a phone still reads them on the background.
public enum LogoInk {
    /// `pixels`: the logo's opaque pixels (any order). Returns (start, end); equal for a one-color logo.
    public static func pick(_ pixels: [ColorCode], background: ColorCode) -> (ColorCode, ColorCode)? {
        let colors = pixels.map(OKLCH.init)
        // Dark modules on a light background only: on a dark one no logo color would scan.
        guard !colors.isEmpty, background.luminance > 0.4 else { return nil }
        // Hue buckets of 30°, weighted by chroma: the logo's main colors, not its white or gray.
        // Each keeps its real average hue (sin/cos), not the bucket's middle.
        var weight = [Double](repeating: 0, count: 12)
        var sum = [(l: Double, c: Double, x: Double, y: Double)](repeating: (0, 0, 0, 0), count: 12)
        for c in colors where c.c > 0.04 {
            let i = Int(c.h / 30) % 12, rad = c.h * .pi / 180
            weight[i] += c.c
            sum[i] = (sum[i].l + c.l * c.c, sum[i].c + c.c * c.c, sum[i].x + cos(rad) * c.c, sum[i].y + sin(rad) * c.c)
        }
        let order = weight.indices.sorted { weight[$0] > weight[$1] }
        func color(_ i: Int) -> OKLCH {
            OKLCH(l: sum[i].l / weight[i], c: sum[i].c / weight[i], h: (atan2(sum[i].y, sum[i].x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360))
        }
        func apart(_ a: OKLCH, _ b: OKLCH) -> Bool { let d = abs(a.h - b.h); return min(d, 360 - d) >= 60 }
        let first: OKLCH, second: OKLCH
        if weight[order[0]] > 0 {
            first = color(order[0])
            // A second hue at least 60° away that carries real weight; otherwise a deeper shade of the first.
            if let other = order.dropFirst().first(where: { weight[$0] > weight[order[0]] * 0.15 && apart(color($0), first) }) {
                second = color(other)
            } else { // a deeper shade of the first, once that one is readable, but never down to black
                let start = OKLCH(readable(first, on: background))
                return (start.color, OKLCH(l: max(start.l - 0.15, start.l * 0.6), c: start.c, h: start.h).color)
            }
        } else { // a black, white or gray logo: its darkest tone
            first = colors.min { $0.l < $1.l }!
            second = first
        }
        return (readable(first, on: background), readable(second, on: background))
    }

    /// Darker until it reaches 3.5:1 (phones read 3:1; a margin for print) against the background (dark modules on a light background).
    static func readable(_ color: OKLCH, on background: ColorCode) -> ColorCode {
        var probe = color
        while probe.l > 0, probe.color.contrast(with: background) < 3.5 || probe.color.luminance > background.luminance {
            probe.l -= 0.02
        }
        return probe.color
    }
}
