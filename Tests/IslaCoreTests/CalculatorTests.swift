import Testing
@testable import IslaCore

@Suite struct CalculatorTests {
    let calc = Calculator()

    func value(_ text: String) throws -> Double { try calc.evaluate(text).value }

    @Test func arithmetic() throws {
        #expect(try value("2+3*4") == 14)
        #expect(try value("(2+3)*4") == 20)
        #expect(try value("2^3^2") == 512)
        #expect(try value("-2^2") == -4)
        #expect(try value("10 mod 3") == 1)
        #expect(try value("5!") == 120)
        #expect(try value("1e3 + 0.5") == 1000.5)
        #expect(try value("7 ÷ 2 × 4 − 1") == 13)
        #expect(try value("1_000_000") == 1_000_000)
    }

    @Test func percentLikePocketCalculator() throws {
        #expect(try value("200 + 10%") == 220)
        #expect(try value("200 - 25%") == 150)
        #expect(try value("50% * 80") == 40)
    }

    @Test func functionsAndConstants() throws {
        #expect(try value("sqrt(16)") == 4)
        #expect(try value("sin(30)") == 0.5 || abs(try value("sin(30)") - 0.5) < 1e-12)
        #expect(try value("sin(180)") == 0)
        #expect(try Calculator(angle: .radians).evaluate("cos(pi)").value == -1)
        #expect(try value("max(1, 9; 4)") == 9)
        #expect(try value("log(1000)") == 3)
        #expect(try Calculator(answer: 21).evaluate("ans*2").value == 42)
    }

    @Test func basesAndBitwise() throws {
        #expect(try value("0xFF") == 255)
        #expect(try value("0b1010 | 0b0101") == 15)
        #expect(try value("0xF0 & 0x3C") == 0x30)
        #expect(try value("6 xor 3") == 5)
        #expect(try value("1 << 10") == 1024)
        #expect(Calculator.bases(42) == ["0x2A", "0b101010", "0o52"])
        #expect(Calculator.bases(1.5) == nil)
        #expect(throws: Calculator.Failure.self) { try value("1.5 & 1") }
    }

    @Test func cssUnits() throws {
        #expect(try calc.evaluate("24px to rem") == .init(value: 1.5, unit: "rem"))
        #expect(try calc.evaluate("2rem in px") == .init(value: 32, unit: "px"))
        #expect(abs(try Calculator(remBase: 10).evaluate("24px to rem").value - 2.4) < 1e-12)
        #expect(try value("12pt to px") == 16)
        #expect(try value("1in to px") == 96)
        #expect(try value("1rem + 8px") == 1.5)
    }

    @Test func otherUnits() throws {
        #expect(abs(try value("5 km to mi") - 3.10686) < 1e-5)
        #expect(abs(try value("212 °F to C") - 100) < 1e-9)
        #expect(try value("1 GiB to MiB") == 1024)
        #expect(try value("90 min to h") == 1.5)
        #expect(try value("2 days to h") == 48)
        #expect(abs(try value("5 cm in in") - 1.9685) < 1e-4)
        #expect(try value("1 km / 100 m") == 10)
        #expect(throws: Calculator.Failure.self) { try value("5 kg to km") }
    }

    @Test func errors() {
        for text in ["", "2+", "(1", "foo", "1/0", "3 $ 4", "200!"] {
            #expect(throws: Calculator.Failure.self, "\(text)") { try value(text) }
        }
    }

    @Test func formatting() {
        #expect(Calculator.format(42) == "42")
        #expect(Calculator.format(0.1 + 0.2) == "0.3")
        #expect(Calculator.format(1.0 / 3) == "0.333333333333")
        #expect(Calculator.format(1.5e21) == "1.5e+21")
    }

    @Test func colorCodes() {
        let c = ColorCode(hex: "#1E90FF")!
        #expect(c.hex == "#1E90FF")
        #expect(c.rgb == "rgb(30, 144, 255)")
        #expect(c.hsl == "hsl(210, 100%, 56%)")
        #expect(ColorCode(hex: "abc")?.hex == "#AABBCC")
        #expect(ColorCode(hex: "zzz") == nil)
        #expect(ColorCode(red: 1.0, green: 0.0, blue: 0.5).hex == "#FF0080")
        #expect(ColorCode(hex: "#FFFFFF")!.prefersDarkText)
        #expect(!ColorCode(hex: "#000000")!.prefersDarkText)
    }

    @Test func colorHistory() {
        var h = ColorHistory(limit: 2)
        let a = ColorCode(hex: "#111111")!, b = ColorCode(hex: "#222222")!, c = ColorCode(hex: "#333333")!
        h.add(a); h.add(b); h.add(a)
        #expect(h.colors == [a, b])
        h.add(c)
        #expect(h.colors == [c, a])
    }
}

@Suite struct CalculatorReviewTests {
    let calc = Calculator()
    func value(_ text: String) throws -> Double { try calc.evaluate(text).value }

    @Test func decimalCommaOutsideParentheses() throws {
        #expect(try value("2,5 + 1") == 3.5)
        #expect(try value("max(1,2)") == 2)
        #expect(try calc.evaluate("1,5rem a px") == .init(value: 24, unit: "px"))
    }

    @Test func zeroBytesAndRoot() throws {
        #expect(try value("0B to KB") == 0)
        #expect(try value("√16 + 1") == 5)
        #expect(abs(try value("5 in in cm") - 12.7) < 1e-9)
    }
}

@Suite struct CalculatorUnitsTests {
    func value(_ text: String, rates: [String: Double] = [:]) throws -> Double {
        try Calculator(rates: rates).evaluate(text).value
    }

    @Test func wordsInBothLanguages() throws {
        #expect(abs(try value("70 kilos a libras") - 154.3236) < 1e-3)
        #expect(abs(try value("1,80 metros a pies") - 5.90551) < 1e-4)
        #expect(try value("2 días a horas") == 48)
        #expect(abs(try value("6 feet to cm") - 182.88) < 1e-9)
    }

    @Test func energyAreaSpeedPressure() throws {
        #expect(abs(try value("500 kcal a kJ") - 2092) < 1e-9)
        #expect(try value("1 kWh to J") == 3_600_000)
        #expect(try value("1 ha a m2") == 10_000)
        #expect(abs(try value("100 kmh to mph") - 62.1371) < 1e-3)
        #expect(abs(try value("1 atm to psi") - 14.6959) < 1e-3)
        #expect(abs(try value("180 deg to rad") - .pi) < 1e-12)
    }

    @Test func currencies() throws {
        let rates = ["USD": 1, "EUR": 0.5, "MXN": 20]
        #expect(try value("100 USD a EUR", rates: rates) == 50)
        #expect(try value("10€ to mxn", rates: rates) == 400)
        #expect(try Calculator(rates: rates).evaluate("5 usd").unit == "USD")
        #expect(throws: Calculator.Failure.self) { try value("100 USD a EUR") } // no rates yet
        #expect(throws: Calculator.Failure.self) { try value("1 USD to kg", rates: rates) }
    }
}

@Suite struct CalculatorReview2Tests {
    func value(_ text: String, _ calc: Calculator = Calculator()) throws -> Double { try calc.evaluate(text).value }

    @Test func thousandsCommas() throws {
        #expect(try value("1,000 + 1") == 1001)
        #expect(try value("1,000,000") == 1_000_000)
        #expect(try value("1,80 + 0") == 1.8)
        #expect(try value("max(1,2)") == 2)
    }

    @Test func functionArguments() throws {
        #expect(abs(try value("sin(90 deg)", Calculator(angle: .radians)) - 1) < 1e-12)
        #expect(abs(try value("cos(3.14159265358979 rad)") + 1) < 1e-12)
        #expect(throws: Calculator.Failure.self) { try value("sqrt(16 m2)") }
    }
}

@Suite struct CurrencyNameTests {
    static let rates: [String: Double] = ["USD": 1, "EUR": 0.5, "NIO": 40, "MXN": 20, "COP": 4000, "CAD": 1.25, "GBP": 0.8, "CHF": 0.9,
                                          "CUP": 24, "NOK": 10, "SEK": 11, "INR": 80, "AUD": 1.5]
    func calc(_ local: String? = "NIO") -> Calculator { Calculator(rates: Self.rates, local: local) }
    func value(_ text: String, _ local: String? = "NIO") throws -> Double { try calc(local).evaluate(text).value }

    @Test func namesInBothLanguages() throws {
        #expect(try value("10 euros a córdobas") == 800)
        #expect(try value("10 Euro a Cordobas") == 800)
        #expect(try value("5 dólares canadienses a dólares") == 4)
        #expect(try value("5 canadian dollars to usd") == 4)
        #expect(try value("euro a córdobas") == 80) // no amount: one
        #expect(try value("80 córdobas nicaragüenses a libras esterlinas") == 1.6)
        #expect(abs(try value("9 swiss francs to usd") - 10) < 1e-9)
    }

    @Test func signs() throws {
        #expect(try value("C$400 a $") == 10)
        #expect(try value("400 C$ a USD") == 10)
        #expect(try value("$10 a C$") == 400)
        #expect(try value("$10 + $5") == 15)
        #expect(try calc().evaluate("$1,000").unit == "USD")
        #expect(try calc("MXN").evaluate("$100").unit == "MXN") // a plain $ is the peso there
        #expect(try calc("CAD").evaluate("C$100").unit == "CAD")
        #expect(try calc("MXN").evaluate("US$100").unit == "USD")
        #expect(throws: Calculator.Failure.self) { try value("3 $ 4") }
        #expect(try value("$-10") == -10)
        #expect(try value("$+5") == 5)
        #expect(try value("C$-400 a $") == -10)
        #expect(try value("$(5+5) a C$") == 400)
        #expect(try value("USD 5 a NIO") == 200)
        #expect(try value("$5 usd a C$") == 200)
        #expect(try value("C$400 a$") == 10)
        #expect(try value("$1,500.75") == 1500.75)
        #expect(try value("$1.500,75") == 1500.75)
        #expect(try value("100 dólares americanos a córdobas") == 4000)
        #expect(throws: Calculator.Failure.self) { try value("$") }
    }

    @Test func localMeaning() throws {
        #expect(try calc("COP").evaluate("100 pesos").unit == "COP")
        #expect(throws: Calculator.Failure.self) { try value("100 pesos") } // which one? it asks
        #expect(calc().suggestions(for: "100 pesos a usd").map(\.code) == ["MXN", "COP"]) // not CUP: "cup" is a measure
    }

    @Test func suggestions() throws {
        func first(_ text: String) -> Calculator.Suggestion? { calc().suggestions(for: text).first }
        #expect(first("100 NIIO a usd") == .init(code: "NIO", expression: "100 NIO a usd"))
        #expect(first("100 usd a NIIO")?.expression == "100 usd a NIO")
        #expect(first("100 cordovas a usd")?.code == "NIO")
        #expect(first("100 dolarez")?.code == "USD")
        #expect(first("100 eurso a usd")?.code == "EUR")
        #expect(first("100 libras a euros")?.code == "GBP")
        #expect(calc().suggestions(for: "100 usd a eur").isEmpty)
        #expect(calc().suggestions(for: "100 xyzzyx").isEmpty)
        #expect(calc().unknownWord(in: "100 xyzzyx") == "xyzzyx")
        #expect(calc().unknownWord(in: "sin(") == nil)
        for typing in ["10 kilom", "10 córd", "100 dol", "10 gram", "1,80 met", "5 mil", "10 yar", "roun", "sqr"] {
            #expect(calc().suggestions(for: typing).isEmpty, "\(typing)")
            #expect(calc().unknownWord(in: typing).map { calc().isStillTyping($0, in: typing) } ?? true, "\(typing)")
        }
        #expect(!calc().isStillTyping("xyzzyx", in: "100 xyzzyx"))
        // The other word of the name wrong, two words wrong, the same one twice.
        #expect(first("100 dolares canadiences a usd") == .init(code: "CAD", expression: "100 CAD a usd"))
        #expect(first("100 canadian dolars to usd")?.code == "CAD")
        #expect(first("100 pesos mexicano a usd")?.code == "MXN")
        #expect(first("100 cordovas a dolarez")?.expression == "100 NIO a USD")
        #expect(first("10 pesos + 5 pesos")?.expression == "10 MXN + 5 MXN")
        #expect(Calculator().suggestions(for: "100 NIIO").isEmpty) // no rates, nothing to offer
    }

    @Test func unitsKeepTheirMeaning() throws {
        #expect(try calc().evaluate("2 cup to ml").unit == "mL")
        #expect(try calc().evaluate("10 libras a kg").unit == "kg")
        #expect(try value("0xFF & 0x3C") == 0x3C)
        #expect(calc().mentionsCurrency(in: "10 córdobas") && calc().mentionsCurrency(in: "$5") && !calc().mentionsCurrency(in: "2 cup a ml"))
    }
}
