import Foundation
import Testing
@testable import IslaCore

@Suite struct DateMathTests {
    var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    // 2026-12-19 10:00 UTC
    var now: Date { Date(timeIntervalSince1970: 1_797_674_400) }
    var es: DateMath { DateMath(now: now, calendar: calendar, dayFirst: true) }
    var en: DateMath { DateMath(now: now, calendar: calendar, dayFirst: false) }

    func ymd(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }

    @Test func offsets() throws {
        guard case .date(let d) = es.evaluate("hoy + 45 días") else { Issue.record(); return }
        #expect(ymd(d) == "2027-2-2")
        guard case .date(let e) = en.evaluate("today +2 weeks - 1 day") else { Issue.record(); return }
        #expect(ymd(e) == "2027-1-1")
        guard case .date(let f) = es.evaluate("mañana +3d") else { Issue.record(); return }
        #expect(ymd(f) == "2026-12-23")
    }

    @Test func daysUntilAndBetween() {
        #expect(es.evaluate("días hasta 25/12") == .days(6))
        #expect(en.evaluate("days until 12/25") == .days(6))
        #expect(es.evaluate("entre 1/3/2026 y 15/8/2026") == .span(167))
        #expect(en.evaluate("between 2026-01-01 and 2027-01-01") == .span(365))
    }

    @Test func timestamps() {
        #expect(es.evaluate("1797674400") == .date(now))
        #expect(es.evaluate("1797674400000") == .date(now))
        #expect(es.evaluate("ahora") == .date(now))
        guard case .date(let d) = es.evaluate("25/12/2026 14:30") else { Issue.record(); return }
        #expect(d.timeIntervalSince1970 == 1_798_209_000)
    }

    @Test func rejects() {
        for text in ["", "31/2/2026", "hola", "hoy + tres días", "25/13", "hoy + 2"] {
            #expect(es.evaluate(text) == nil, "\(text)")
        }
    }
}

@Suite struct PaletteTests {
    @Test func oklchRoundTrip() {
        for hex in ["#0A84FF", "#FF375F", "#30D158", "#000000", "#FFFFFF", "#808080"] {
            #expect(OKLCH(ColorCode(hex: hex)!).color.hex == hex)
        }
    }

    @Test func scaleFrom50To1000() {
        let source = ColorCode(hex: "#0A84FF")!
        let p = Palette(name: "Marca", from: source)
        #expect(p.steps.map(\.level) == [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950, 1000])
        #expect(p.steps.filter(\.isSource).map(\.color) == [source])
        // Lighter to darker, all the way.
        let lightness = p.steps.map { OKLCH($0.color).l }
        #expect(zip(lightness, lightness.dropFirst()).allSatisfy { $0 > $1 })
        #expect(lightness.first! > 0.95 && lightness.last! < 0.25)
    }

    @Test func editing() {
        var p = Palette(name: "Brand Blue", from: ColorCode(hex: "#0A84FF")!)
        #expect(p.insert(after: 100) == 150)
        #expect(p.insert(after: 1000) == nil)
        #expect(p.steps.map(\.level).prefix(4) == [50, 100, 150, 200])
        p.toggleDeprecated(150)
        p.remove(950)
        p.replace(50, with: ColorCode(hex: "#FFFFFF")!)
        #expect(!p.css.contains("150") && !p.css.contains("950"))
        #expect(p.css.contains("--brand-blue-50: #FFFFFF;"))
        #expect(p.tailwind.hasPrefix("'brand-blue': {"))
        #expect(p.swiftUI.contains("static let brandBlue500"))
        #expect(p.json.contains("\"1000\": \"#"))
    }

    @Test func slug() {
        #expect(Palette(name: "Éxito Verde!", steps: []).slug == "exito-verde")
        #expect(Palette(name: "  ", steps: []).slug == "color")
    }
}

@Suite struct QRPayloadTests {
    @Test func wifi() {
        #expect(QRPayload.wifi(network: "Casa;5G", password: "a:b\\c") == "WIFI:T:WPA;S:Casa\\;5G;P:a\\:b\\\\c;;")
        #expect(QRPayload.wifi(network: "Libre", password: "") == "WIFI:T:nopass;S:Libre;;")
    }

    @Test func trimAndEyes() {
        let rows = [[false, false, false], [false, true, false], [false, false, true], [false, false, false]]
        #expect(QRPayload.trimmed(rows) == [[true, false], [false, true]])
        #expect(QRPayload.trimmed([[false]]) == [])
        #expect(QRPayload.isEye(row: 0, col: 20, size: 21))
        #expect(!QRPayload.isEye(row: 20, col: 20, size: 21))
    }
}

@Suite struct DateMathReviewTests {
    var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    var es: DateMath { DateMath(now: Date(timeIntervalSince1970: 1_797_674_400), calendar: calendar, dayFirst: true) }

    @Test func reviewCases() {
        #expect(es.evaluate("12345678901234567890123") == nil)
        #expect(es.evaluate("desde 1/3/2026 hasta 15/8/2026") == .span(167))
        #expect(es.evaluate("entre 15/8/2026 y 1/3/2026") == .span(-167))
        #expect(es.evaluate("días hasta 1/1") == .days(13))
        #expect(es.evaluate("días hasta el 25/12") == .days(6))
        #expect(es.evaluate("2026-12-19T10:00:00Z") == .date(Date(timeIntervalSince1970: 1_797_674_400)))
        guard case .date(let d) = es.evaluate("mañana 9:00") else { Issue.record(); return }
        #expect(d.timeIntervalSince1970 == 1_797_674_400 - 36_000 + 86_400 + 32_400)
        guard case .date(let b) = es.evaluate("15/8/85") else { Issue.record(); return }
        #expect(calendar.component(.year, from: b) == 1985)
    }
}

@Suite struct LogoInkTests {
    let white = ColorCode(hex: "#FFFFFF")!

    @Test func twoColorLogoGivesAGradient() throws {
        let pixels = Array(repeating: ColorCode(hex: "#FF9500")!, count: 50) + Array(repeating: ColorCode(hex: "#0A84FF")!, count: 40)
            + Array(repeating: white, count: 100)
        let (a, b) = try #require(LogoInk.pick(pixels, background: white))
        #expect(a != b)
        #expect(a.contrast(with: white) >= 3.5 && b.contrast(with: white) >= 3.5)
        #expect(OKLCH(a).h > 30 && OKLCH(a).h < 90)   // orange first: it covers more
        #expect(OKLCH(b).h > 220 && OKLCH(b).h < 280) // then blue
    }

    @Test func grayLogoAndEmpty() throws {
        let (a, b) = try #require(LogoInk.pick([ColorCode(hex: "#888888")!, white], background: white))
        #expect(a == b && a.contrast(with: white) >= 3.5)
        #expect(LogoInk.pick([], background: white) == nil)
    }

    @Test func oneHueGivesADeeperShade() throws {
        let (a, b) = try #require(LogoInk.pick(Array(repeating: ColorCode(hex: "#30D158")!, count: 10), background: white))
        #expect(a != b && OKLCH(b).l < OKLCH(a).l)
    }
}

@Suite struct LogoInkReviewTests {
    @Test func darkBackgroundOffersNothing() {
        #expect(LogoInk.pick([ColorCode(hex: "#FF9500")!], background: ColorCode(hex: "#0B1A33")!) == nil)
    }

    @Test func keepsTheRealHue() throws {
        let red = ColorCode(hex: "#FF3B30")!
        let (a, _) = try #require(LogoInk.pick(Array(repeating: red, count: 10), background: ColorCode(hex: "#FFFFFF")!))
        #expect(abs(OKLCH(a).h - OKLCH(red).h) < 3)
    }
}
