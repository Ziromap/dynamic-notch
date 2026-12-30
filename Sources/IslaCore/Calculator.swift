import Foundation

/// The Herramientas calculator: arithmetic, functions, hex/binary, bitwise operators and unit
/// conversions ("24px to rem", "5 km in mi", "100 °F to C"), evaluated from typed text.
public struct Calculator {
    public enum Angle: String, Sendable { case degrees, radians }

    public struct Result: Equatable, Sendable {
        public let value: Double
        /// The unit symbol the value is in, if it has one.
        public let unit: String?
    }

    public struct Failure: Error, Equatable { public let message: String }

    /// CSS pixels per rem/em.
    public var remBase: Double
    public var angle: Angle
    /// The previous result, as `ans`.
    public var answer: Double
    /// Exchange rates: units of each currency (ISO code) per 1 US dollar. Empty: no currencies.
    public var rates: [String: Double]
    /// Your region's currency: what "$" or "pesos" means where you live.
    public var local: String?

    public init(remBase: Double = 16, angle: Angle = .degrees, answer: Double = 0, rates: [String: Double] = [:], local: String? = nil) {
        self.remBase = remBase
        self.angle = angle
        self.answer = answer
        self.rates = rates
        self.local = local
    }

    /// The ISO code if `name` is a currency in `rates` ("usd", "€", "C$", "córdobas", "dólares canadienses"), else nil.
    public func currency(named name: String) -> String? {
        guard !rates.isEmpty else { return nil }
        let code = name.count == 3 && rates[name.uppercased()] != nil ? name.uppercased()
            : Currencies.code(forSign: name, local: local) ?? Currencies.code(named: name, local: local)
        return code.flatMap { rates[$0] != nil ? $0 : nil }
    }

    public func evaluate(_ text: String) throws(Failure) -> Result {
        var parser = Parser(tokens: try Self.tokenize(text), calc: self)
        let value = try parser.conversion()
        guard parser.done else { throw Failure(message: "unexpected \(parser.peek ?? "")") }
        guard value.number.isFinite else { throw Failure(message: "not a number") }
        return Result(value: value.number, unit: value.unit?.symbol)
    }

    // MARK: Units

    /// The units you can type, by name (case-sensitive first, then lowercased). CSS px is 1/96 in and
    /// pt 1/72 in, as browsers define them; rem/em follow `remBase`.
    public func unit(named name: String) -> Dimension? {
        if let unit = units[name] ?? units[name.lowercased()] ?? units[name.lowercased().folding(options: .diacriticInsensitive, locale: nil)] {
            return unit
        }
        if let code = currency(named: name), let rate = rates[code], rate > 0 {
            return UnitCurrency(symbol: code, converter: UnitConverterLinear(coefficient: 1 / rate))
        }
        let base = 0.0254 / 96 * remBase
        switch name.lowercased() {
        case "rem": return UnitLength(symbol: "rem", converter: UnitConverterLinear(coefficient: base))
        case "em": return UnitLength(symbol: "em", converter: UnitConverterLinear(coefficient: base))
        default: return nil
        }
    }

    var unitNames: Dictionary<String, Dimension>.Keys { units.keys }

    private let units: [String: Dimension] = {
        let px = UnitLength(symbol: "px", converter: UnitConverterLinear(coefficient: 0.0254 / 96))
        let pt = UnitLength(symbol: "pt", converter: UnitConverterLinear(coefficient: 0.0254 / 72))
        let day = UnitDuration(symbol: "d", converter: UnitConverterLinear(coefficient: 86_400))
        let week = UnitDuration(symbol: "wk", converter: UnitConverterLinear(coefficient: 604_800))
        let c = UnitTemperature.celsius, f = UnitTemperature.fahrenheit, k = UnitTemperature.kelvin
        // Words people type, in Spanish and English (accents are ignored when looking them up).
        let words: [String: Dimension] = [
            "metro": UnitLength.meters, "metros": UnitLength.meters, "meter": UnitLength.meters,
            "meters": UnitLength.meters, "centimetro": UnitLength.centimeters, "centimetros": UnitLength.centimeters,
            "milimetros": UnitLength.millimeters, "kilometro": UnitLength.kilometers, "kilometros": UnitLength.kilometers,
            "milla": UnitLength.miles, "millas": UnitLength.miles, "mile": UnitLength.miles, "miles": UnitLength.miles,
            "pie": UnitLength.feet, "pies": UnitLength.feet, "foot": UnitLength.feet, "feet": UnitLength.feet,
            "pulgada": UnitLength.inches, "pulgadas": UnitLength.inches, "inches": UnitLength.inches,
            "kilometer": UnitLength.kilometers, "kilometers": UnitLength.kilometers, "centimeter": UnitLength.centimeters,
            "centimeters": UnitLength.centimeters, "millimeters": UnitLength.millimeters, "yard": UnitLength.yards, "yards": UnitLength.yards,
            "hrs": UnitDuration.hours, "mins": UnitDuration.minutes, "cups": UnitVolume.cups,
            "yarda": UnitLength.yards, "yardas": UnitLength.yards,
            "kilo": UnitMass.kilograms, "kilos": UnitMass.kilograms, "kilogramo": UnitMass.kilograms,
            "kilogramos": UnitMass.kilograms, "kilograms": UnitMass.kilograms, "gramo": UnitMass.grams,
            "gramos": UnitMass.grams, "grams": UnitMass.grams, "libra": UnitMass.pounds, "libras": UnitMass.pounds,
            "pound": UnitMass.pounds, "pounds": UnitMass.pounds, "onza": UnitMass.ounces, "onzas": UnitMass.ounces,
            "ounces": UnitMass.ounces, "t": UnitMass.metricTons, "tonelada": UnitMass.metricTons,
            "toneladas": UnitMass.metricTons, "tonnes": UnitMass.metricTons, "st": UnitMass.stones,
            "litro": UnitVolume.liters, "litros": UnitVolume.liters, "liters": UnitVolume.liters,
            "mililitros": UnitVolume.milliliters, "galon": UnitVolume.gallons, "galones": UnitVolume.gallons,
            "gallons": UnitVolume.gallons, "cup": UnitVolume.cups, "taza": UnitVolume.cups, "tazas": UnitVolume.cups,
            "floz": UnitVolume.fluidOunces, "m3": UnitVolume.cubicMeters,
            "segundos": UnitDuration.seconds, "seconds": UnitDuration.seconds, "minutos": UnitDuration.minutes,
            "minutes": UnitDuration.minutes, "hora": UnitDuration.hours, "horas": UnitDuration.hours,
            "hours": UnitDuration.hours,
            // Energy
            "j": UnitEnergy.joules, "kj": UnitEnergy.kilojoules, "cal": UnitEnergy.calories,
            "kcal": UnitEnergy.kilocalories, "wh": UnitEnergy(symbol: "Wh", converter: UnitConverterLinear(coefficient: 3600)),
            "kwh": UnitEnergy.kilowattHours, "julio": UnitEnergy.joules, "julios": UnitEnergy.joules,
            "joule": UnitEnergy.joules, "joules": UnitEnergy.joules, "caloria": UnitEnergy.calories,
            "calorias": UnitEnergy.calories, "calories": UnitEnergy.calories,
            "kilocalorias": UnitEnergy.kilocalories, "ev": UnitEnergy(symbol: "eV", converter: UnitConverterLinear(coefficient: 1.602176634e-19)),
            // Area
            "m2": UnitArea.squareMeters, "cm2": UnitArea.squareCentimeters, "km2": UnitArea.squareKilometers,
            "ft2": UnitArea.squareFeet, "in2": UnitArea.squareInches, "ha": UnitArea.hectares,
            "hectareas": UnitArea.hectares, "acre": UnitArea.acres, "acres": UnitArea.acres,
            // Speed ("/" can't be part of a name)
            "kmh": UnitSpeed.kilometersPerHour, "kph": UnitSpeed.kilometersPerHour, "mph": UnitSpeed.milesPerHour,
            "mps": UnitSpeed.metersPerSecond, "knot": UnitSpeed.knots, "knots": UnitSpeed.knots,
            "nudos": UnitSpeed.knots,
            // Power and pressure
            "w": UnitPower.watts, "kw": UnitPower.kilowatts, "hp": UnitPower.horsepower,
            "pa": UnitPressure.newtonsPerMetersSquared, "kpa": UnitPressure.kilopascals, "bar": UnitPressure.bars,
            "psi": UnitPressure.poundsForcePerSquareInch, "atm": UnitPressure(symbol: "atm", converter: UnitConverterLinear(coefficient: 101_325)),
            // Angles
            "deg": UnitAngle.degrees, "grados": UnitAngle.degrees, "degrees": UnitAngle.degrees, "rad": UnitAngle.radians,
            "radianes": UnitAngle.radians, "radians": UnitAngle.radians,
        ]
        let dayWords: [String: Dimension] = ["dia": day, "dias": day, "semana": week, "semanas": week, "weeks": week]
        return words.merging(dayWords) { $1 }.merging([
            "px": px, "pt": pt, "mm": UnitLength.millimeters, "cm": UnitLength.centimeters, "m": UnitLength.meters,
            "km": UnitLength.kilometers, "in": UnitLength.inches, "inch": UnitLength.inches, "ft": UnitLength.feet,
            "yd": UnitLength.yards, "mi": UnitLength.miles,
            "mg": UnitMass.milligrams, "g": UnitMass.grams, "kg": UnitMass.kilograms, "oz": UnitMass.ounces,
            "lb": UnitMass.pounds, "lbs": UnitMass.pounds,
            "c": c, "°c": c, "celsius": c, "f": f, "°f": f, "fahrenheit": f, "k": k, "kelvin": k,
            "ml": UnitVolume.milliliters, "l": UnitVolume.liters, "gal": UnitVolume.gallons,
            "ms": UnitDuration.milliseconds, "s": UnitDuration.seconds, "sec": UnitDuration.seconds,
            "min": UnitDuration.minutes, "h": UnitDuration.hours, "hr": UnitDuration.hours, "d": day, "day": day,
            "days": day, "wk": week, "week": week,
            "bit": UnitInformationStorage.bits, "B": UnitInformationStorage.bytes,
            "KB": UnitInformationStorage.kilobytes, "MB": UnitInformationStorage.megabytes,
            "GB": UnitInformationStorage.gigabytes, "TB": UnitInformationStorage.terabytes,
            "KiB": UnitInformationStorage.kibibytes, "MiB": UnitInformationStorage.mebibytes,
            "GiB": UnitInformationStorage.gibibytes, "TiB": UnitInformationStorage.tebibytes,
            "b": UnitInformationStorage.bytes, "kb": UnitInformationStorage.kilobytes,
            "mb": UnitInformationStorage.megabytes, "gb": UnitInformationStorage.gigabytes,
            "tb": UnitInformationStorage.terabytes, "kib": UnitInformationStorage.kibibytes,
            "mib": UnitInformationStorage.mebibytes, "gib": UnitInformationStorage.gibibytes,
        ]) { $1 }
    }()

    // MARK: Tokens

    /// "1,000" and "1,000,000" group thousands; any other comma is decimal ("2,5", "1,80").
    /// With both, the last one is the decimal: "1,500.75", "1.500,75".
    static func commas(_ number: String) -> String {
        if let comma = number.lastIndex(of: ","), let dot = number.lastIndex(of: ".") {
            let (group, decimal) = comma < dot ? (",", dot) : (".", comma)
            let groups = number[..<decimal].components(separatedBy: group)
            if groups.count > 1, groups.dropFirst().allSatisfy({ $0.count == 3 && $0.allSatisfy(\.isNumber) }) {
                return groups.joined() + "." + number[number.index(after: decimal)...]
            }
        }
        let groups = number.split(separator: ",", omittingEmptySubsequences: false)
        guard groups.count > 1 else { return number }
        let thousands = groups.dropFirst().allSatisfy { $0.count == 3 && $0.allSatisfy(\.isNumber) }
        return thousands ? groups.joined() : number.replacingOccurrences(of: ",", with: ".")
    }

    static func tokenize(_ text: String) throws(Failure) -> [String] {
        var tokens: [String] = []
        var chars = Array(text)
        chars = chars.map { $0 == "×" ? "*" : $0 == "÷" ? "/" : $0 == "−" ? "-" : $0 }
        var i = 0, depth = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace { i += 1; continue }
            if ch.isNumber || (ch == "." && i + 1 < chars.count && chars[i + 1].isNumber) {
                var j = i
                if ch == "0", i + 2 < chars.count, "xXbBoO".contains(chars[i + 1]), chars[i + 2].isHexDigit {
                    j = i + 2
                    while j < chars.count, chars[j].isHexDigit || chars[j] == "_" { j += 1 }
                } else {
                    // A comma between digits outside parentheses is a decimal comma ("2,5"); inside, it
                    // separates arguments ("max(1,2)").
                    while j < chars.count, chars[j].isNumber || chars[j] == "." || chars[j] == "_"
                            || (chars[j] == "," && depth == 0 && j + 1 < chars.count && chars[j + 1].isNumber) { j += 1 }
                    // Exponent: 1e3, 2.5E-4.
                    if j < chars.count, "eE".contains(chars[j]) {
                        var k = j + 1
                        if k < chars.count, "+-".contains(chars[k]) { k += 1 }
                        if k < chars.count, chars[k].isNumber {
                            j = k
                            while j < chars.count, chars[j].isNumber { j += 1 }
                        }
                    }
                }
                tokens.append(Self.commas(String(chars[i..<j]).replacingOccurrences(of: "_", with: "")))
                i = j
            } else if ch.isLetter || ch == "°" || ch == "π" || ch == "$" || Currencies.signs[String(ch)] != nil {
                var j = i + 1
                if ch.isLetter && ch != "π" || ch == "°" {
                    while j < chars.count, chars[j].isLetter || chars[j].isNumber { j += 1 }
                    // "C$", "US$": letters that belong to the sign after them.
                    if j < chars.count, chars[j] == "$", Currencies.code(forSign: String(chars[i...j]), local: nil) != nil { j += 1 }
                }
                tokens.append(String(chars[i..<j]))
                i = j
            } else if i + 1 < chars.count, ["<<", ">>", "->", "**"].contains(String(chars[i...i + 1])) {
                tokens.append(String(chars[i...i + 1]) == "**" ? "^" : String(chars[i...i + 1]))
                i += 2
            } else if "+-*/^%!()&|,;→√".contains(ch) {
                if ch == "(" { depth += 1 } else if ch == ")" { depth -= 1 }
                tokens.append(String(ch))
                i += 1
            } else {
                throw Failure(message: "unexpected \(ch)")
            }
        }
        return tokens
    }
}

private struct Value {
    var number: Double
    var unit: Dimension?
    /// Typed as "10%": `a + 10%` then means a plus 10 % of a, like a pocket calculator.
    var percent = false

    func converted(to target: Dimension) throws(Calculator.Failure) -> Value {
        guard let unit else { return Value(number: number, unit: target) }
        guard type(of: unit).baseUnit().symbol == type(of: target).baseUnit().symbol else {
            throw Calculator.Failure(message: "can't convert \(unit.symbol) to \(target.symbol)")
        }
        let base = unit.converter.baseUnitValue(fromValue: number)
        return Value(number: target.converter.value(fromBaseUnitValue: base), unit: target)
    }
}

private struct Parser {
    let tokens: [String]
    let calc: Calculator
    var index = 0

    init(tokens: [String], calc: Calculator) {
        self.tokens = tokens
        self.calc = calc
    }

    var done: Bool { index == tokens.count }
    var peek: String? { index < tokens.count ? tokens[index] : nil }

    mutating func take(_ options: String...) -> String? {
        guard let token = peek, options.contains(token.lowercased()) else { return nil }
        index += 1
        return token
    }

    mutating func expect(_ token: String) throws(Calculator.Failure) {
        guard take(token) != nil else { throw Calculator.Failure(message: "expected \(token)") }
    }

    /// `expr [to|in|as|a|en|→|-> unit]`
    mutating func conversion() throws(Calculator.Failure) -> Value {
        var value = try bitOr()
        if take("to", "in", "as", "a", "en", "→", "->") != nil {
            guard let (unit, length) = unitAhead() else { throw Calculator.Failure(message: "unknown unit") }
            index += length
            value = try value.converted(to: unit)
        }
        return value
    }

    /// The unit at this point and how many words it takes: "km", or "dólares canadienses".
    func unitAhead() -> (Dimension, Int)? {
        for length in [3, 2, 1] where index + length <= tokens.count {
            let words = tokens[index..<index + length]
            if length > 1, !words.allSatisfy({ $0.first?.isLetter == true }) { continue }
            if let unit = calc.unit(named: words.joined(separator: " ")) { return (unit, length) }
        }
        return nil
    }

    mutating func bitOr() throws(Calculator.Failure) -> Value {
        var value = try bitXor()
        while take("|") != nil { value = try integers(value, try bitXor(), |) }
        return value
    }

    mutating func bitXor() throws(Calculator.Failure) -> Value {
        var value = try bitAnd()
        while take("xor") != nil { value = try integers(value, try bitAnd(), ^) }
        return value
    }

    mutating func bitAnd() throws(Calculator.Failure) -> Value {
        var value = try shift()
        while take("&") != nil { value = try integers(value, try shift(), &) }
        return value
    }

    mutating func shift() throws(Calculator.Failure) -> Value {
        var value = try sum()
        while let op = take("<<", ">>") {
            let rhs = try sum()
            value = try integers(value, rhs) { a, b in
                b >= 64 ? 0 : op == "<<" ? a << b : a >> b
            }
        }
        return value
    }

    func integers(_ a: Value, _ b: Value, _ op: (Int64, Int64) -> Int64) throws(Calculator.Failure) -> Value {
        guard a.unit == nil, b.unit == nil, let x = Int64(exactly: a.number), let y = Int64(exactly: b.number) else {
            throw Calculator.Failure(message: "bitwise operators need whole numbers")
        }
        return Value(number: Double(op(x, y)))
    }

    mutating func sum() throws(Calculator.Failure) -> Value {
        var value = try product()
        while let op = take("+", "-") {
            let rhs = try product()
            let sign = op == "+" ? 1.0 : -1.0
            if rhs.percent, rhs.unit == nil {
                value.number += sign * value.number * rhs.number
            } else {
                let other = try value.unit.map { u throws(Calculator.Failure) in try rhs.converted(to: u) } ?? rhs
                if value.unit == nil, rhs.unit != nil { value.unit = rhs.unit }
                value.number += sign * other.number
            }
            value.percent = false
        }
        return value
    }

    mutating func product() throws(Calculator.Failure) -> Value {
        var value = try unary()
        while let op = take("*", "/", "mod") {
            let rhs = try unary()
            guard value.unit == nil || rhs.unit == nil || op == "/" else {
                throw Calculator.Failure(message: "can't multiply two units")
            }
            switch op {
            case "*": value.number *= rhs.number
            case "/":
                if let unit = value.unit, rhs.unit != nil { // 1 km / 100 m = 10, no unit
                    value = Value(number: value.number / (try rhs.converted(to: unit)).number)
                } else {
                    value.number /= rhs.number
                }
            default: value.number = value.number.truncatingRemainder(dividingBy: rhs.number)
            }
            value.unit = value.unit ?? (op == "*" ? rhs.unit : nil)
            value.percent = false
        }
        return value
    }

    mutating func unary() throws(Calculator.Failure) -> Value {
        if take("-") != nil { var v = try unary(); v.number.negate(); return v }
        if take("+") != nil { return try unary() }
        return try power()
    }

    mutating func power() throws(Calculator.Failure) -> Value {
        var base = try postfix()
        if take("^") != nil {
            let exponent = try unary() // right-associative: 2^3^2 = 2^9
            base.number = pow(base.number, exponent.number)
            base.percent = false
        }
        return base
    }

    mutating func postfix() throws(Calculator.Failure) -> Value {
        var value = try primary()
        while let op = take("%", "!") {
            if op == "%" {
                value.number /= 100
                value.percent = true
            } else {
                guard let n = Int(exactly: value.number), (0...170).contains(n) else {
                    throw Calculator.Failure(message: "factorial needs 0…170")
                }
                value.number = (0..<n).reduce(1.0) { $0 * Double($1 + 1) }
            }
        }
        return value
    }

    mutating func primary() throws(Calculator.Failure) -> Value {
        guard let token = peek else { throw Calculator.Failure(message: "incomplete") }
        index += 1
        if token == "(" {
            let value = try conversion()
            try expect(")")
            return try withUnit(value)
        }
        if let number = Self.number(token) { return try withUnit(Value(number: number)) }
        // "$10", "C$500", "$-5", "$(2+3)": the sign first.
        if token.last?.isLetter == false, calc.currency(named: token) != nil, let unit = calc.unit(named: token) {
            let negative = take("-") != nil
            if !negative { _ = take("+") }
            guard peek == "(" || peek.flatMap(Self.number) != nil else { throw Calculator.Failure(message: "incomplete") }
            let amount = try primary()
            guard amount.unit == nil || amount.unit is UnitCurrency else { throw Calculator.Failure(message: "unexpected unit") }
            return Value(number: negative ? -amount.number : amount.number, unit: amount.unit ?? unit) // "$5 MXN": the code says which $
        }
        if token == "√", peek != "(" { return Value(number: try unary().number.squareRoot()) } // √16
        let name = token.lowercased()
        if take("(") != nil {
            var args: [Double] = []
            if take(")") == nil {
                repeat {
                    let arg = try conversion()
                    if let unit = arg.unit { // an angle follows its own unit ("sin(90 deg)"); others aren't functions' business
                        guard type(of: unit).baseUnit().symbol == UnitAngle.baseUnit().symbol else {
                            throw Calculator.Failure(message: "functions take plain numbers")
                        }
                        args.append(try arg.converted(to: calc.angle == .degrees ? UnitAngle.degrees : UnitAngle.radians).number)
                    } else {
                        args.append(arg.number)
                    }
                } while take(",", ";") != nil
                try expect(")")
            }
            return Value(number: try call(name, args))
        }
        switch name {
        case "pi", "π": return Value(number: .pi)
        case "e": return Value(number: M_E)
        case "tau": return Value(number: 2 * .pi)
        case "ans": return Value(number: calc.answer)
        default:
            // A currency on its own is one of it ("euro a córdobas"); before a number, that many ("USD 5").
            index -= 1
            guard token.last?.isLetter == true, let (unit, length) = unitAhead(),
                  unit is UnitCurrency else { throw Calculator.Failure(message: "unknown \(token)") }
            index += length
            guard let amount = peek.flatMap(Self.number) else { return Value(number: 1, unit: unit) }
            index += 1
            return Value(number: amount, unit: unit)
        }
    }

    /// A unit right after a number or parenthesis: "24px", "(2+3) km".
    mutating func withUnit(_ value: Value) throws(Calculator.Failure) -> Value {
        guard value.unit == nil, let name = peek, let (unit, length) = unitAhead() else { return value }
        // "in" between two values is the conversion keyword: "5 cm in in".
        // "5 in in cm" is 5 inches; "5 in cm" converts.
        if name == "in", index + 1 < tokens.count, calc.unit(named: tokens[index + 1]) != nil,
           !["in", "to", "as", "a", "en"].contains(tokens[index + 1]) { return value }
        index += length
        return Value(number: value.number, unit: unit)
    }

    static func number(_ token: String) -> Double? {
        let lower = token.lowercased()
        for (prefix, radix) in [("0x", 16), ("0b", 2), ("0o", 8)] where lower.hasPrefix(prefix) {
            return UInt64(lower.dropFirst(2), radix: radix).map { Double($0) }
        }
        guard token.first?.isNumber == true || token.first == "." else { return nil }
        return Double(token)
    }

    func call(_ name: String, _ args: [Double]) throws(Calculator.Failure) -> Double {
        let toRadians = calc.angle == .degrees ? Double.pi / 180 : 1
        let one: ((Double) -> Double)? = switch name {
        case "sqrt", "√": { $0.squareRoot() }
        case "cbrt": { cbrt($0) }
        case "abs": { abs($0) }
        case "round": { $0.rounded() }
        case "floor": { $0.rounded(.down) }
        case "ceil": { $0.rounded(.up) }
        case "ln": { log($0) }
        case "log": { log10($0) }
        case "log2": { log2($0) }
        case "exp": { exp($0) }
        case "sin": { sin($0 * toRadians) }
        case "cos": { cos($0 * toRadians) }
        case "tan": { tan($0 * toRadians) }
        case "asin": { asin($0) / toRadians }
        case "acos": { acos($0) / toRadians }
        case "atan": { atan($0) / toRadians }
        default: nil
        }
        if let one {
            guard args.count == 1 else { throw Calculator.Failure(message: "\(name) takes one value") }
            let result = one(args[0])
            // sin(180°) is exactly 0, not 1.2e-16.
            return abs(result) < 1e-12 && ["sin", "cos", "tan"].contains(name) ? 0 : result
        }
        switch name {
        case "min" where !args.isEmpty: return args.min()!
        case "max" where !args.isEmpty: return args.max()!
        case "pow" where args.count == 2: return pow(args[0], args[1])
        case "hypot" where args.count == 2: return hypot(args[0], args[1])
        default: throw Calculator.Failure(message: "unknown \(name)")
        }
    }
}

extension Calculator {
    /// "42", "0.1", "1.5e+21": up to 12 significant digits, no trailing zeros.
    public static func format(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        var text = String(format: "%.12g", value)
        if text.contains("."), !text.contains("e") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }

    /// Other bases for a whole result ("0x2A", "0b101010", "0o52"), nil otherwise.
    public static func bases(_ value: Double) -> [String]? {
        guard let n = Int64(exactly: value), n >= 0 else { return nil }
        return ["0x" + String(n, radix: 16, uppercase: true), "0b" + String(n, radix: 2), "0o" + String(n, radix: 8)]
    }
}

/// Money, in US dollars at base; each currency is built from today's rate.
final class UnitCurrency: Dimension, @unchecked Sendable {
    override class func baseUnit() -> UnitCurrency {
        UnitCurrency(symbol: "USD", converter: UnitConverterLinear(coefficient: 1))
    }
}

/// A color as HEX/RGB/HSL text, for the Herramientas color picker.
public struct ColorCode: Codable, Hashable, Sendable {
    /// 0…255 each, sRGB.
    public let red: Int, green: Int, blue: Int

    public init(red: Int, green: Int, blue: Int) {
        (self.red, self.green, self.blue) = (Self.byte(red), Self.byte(green), Self.byte(blue))
    }

    /// From 0…1 components.
    public init(red: Double, green: Double, blue: Double) {
        self.init(red: Int((red * 255).rounded()), green: Int((green * 255).rounded()), blue: Int((blue * 255).rounded()))
    }

    /// "#1A2B3C", "1a2b3c" or "#abc".
    public init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        if text.count == 3 { text = text.map { "\($0)\($0)" }.joined() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(red: Int(value >> 16 & 0xFF), green: Int(value >> 8 & 0xFF), blue: Int(value & 0xFF))
    }

    private static func byte(_ value: Int) -> Int { min(255, max(0, value)) }

    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
    public var rgb: String { "rgb(\(red), \(green), \(blue))" }

    public var hsl: String {
        let r = Double(red) / 255, g = Double(green) / 255, b = Double(blue) / 255
        let high = max(r, g, b), low = min(r, g, b), l = (high + low) / 2
        var h = 0.0, s = 0.0
        if high != low {
            let d = high - low
            s = l > 0.5 ? d / (2 - high - low) : d / (high + low)
            h = high == r ? (g - b) / d + (g < b ? 6 : 0) : high == g ? (b - r) / d + 2 : (r - g) / d + 4
            h *= 60
        }
        return "hsl(\(Int(h.rounded())), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%)"
    }

    /// SwiftUI, for Apple developers.
    public var swiftUI: String {
        func c(_ v: Int) -> String { Calculator.format((Double(v) / 255 * 1000).rounded() / 1000) }
        return "Color(red: \(c(red)), green: \(c(green)), blue: \(c(blue)))"
    }

    /// WCAG relative luminance, 0 (black) … 1 (white).
    public var luminance: Double {
        func lin(_ v: Int) -> Double { let c = Double(v) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(red) + 0.7152 * lin(green) + 0.0722 * lin(blue)
    }

    /// WCAG contrast ratio, 1…21.
    public func contrast(with other: ColorCode) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Black or white text, whichever reads better on this color.
    public var prefersDarkText: Bool { luminance > 0.179 }
}

/// Picked colors, newest first, without repeats.
public struct ColorHistory: Equatable, Sendable {
    public private(set) var colors: [ColorCode]
    public let limit: Int

    public init(colors: [ColorCode] = [], limit: Int = 24) {
        self.limit = limit
        self.colors = Array(colors.prefix(limit))
    }

    public mutating func add(_ color: ColorCode) {
        colors.removeAll { $0 == color }
        colors.insert(color, at: 0)
        if colors.count > limit { colors.removeLast(colors.count - limit) }
    }

    public mutating func remove(_ color: ColorCode) { colors.removeAll { $0 == color } }
    public mutating func clear() { colors.removeAll() }
}
