import Foundation
import GameCore

public struct ExchangeRates: Equatable, Sendable {
    public var drift: [String: Double]

    public init(drift: [String: Double] = [:]) { self.drift = drift }

    public func rate(_ country: Country) -> Double { country.fx * (drift[country.code] ?? 1) }

    public mutating func monthlyDrift(book: CountryBook, homeCode: String, random: inout DeterministicRandom) {
        for c in book.countries {
            if c.code == homeCode { continue }
            let p = drift[c.code] ?? 1
            drift[c.code] = clamp(p * (1 + random.gauss() * 0.012 + (1 - p) * 0.06), 0.8, 1.25)
        }
    }
}

public struct Currency: Sendable {
    public let country: Country
    public let rate: Double

    public var numbers: NumberStyle { NumberStyle.home }

    public init(country: Country, rates: ExchangeRates) {
        self.country = country
        self.rate = rates.rate(country)
    }

    public static func nicePrice(_ v: Double) -> Double {
        let a = abs(v)
        if a < 0.5 { return v }
        let st: Double
        if a < 10 { st = 0.5 } else if a < 20 { st = 1 } else if a < 100 { st = 5 } else if a < 500 { st = 10 }
        else if a < 1000 { st = 50 } else if a < 5000 { st = 100 } else if a < 10000 { st = 500 }
        else if a < 50000 { st = 1000 } else if a < 100000 { st = 5000 }
        else {
            let e = pow(10, (log10(a)).rounded(.down) - 1)
            let r = a / e
            st = r < 25 ? e : (r < 50 ? 2.5 * e : 5 * e)
        }
        let r = jsRound(a / st) * st
        return v < 0 ? -r : r
    }

    public func shownDifference(_ total: Double, _ parts: [Double]) -> Double {
        (jsRound(total / rate) - parts.reduce(0) { $0 + jsRound($1 / rate) }) * rate
    }

    public func shownParts(_ parts: [Double], total: Double) -> [Double] {
        guard let biggest = parts.indices.max(by: { parts[$0] < parts[$1] }) else { return parts }
        var out = parts
        out[biggest] = shownDifference(total, parts.indices.filter { $0 != biggest }.map { parts[$0] })
        return out
    }

    public func tidy(_ v: Double) -> Double { Currency.nicePrice(v / rate) * rate }

    public func roundedStep(_ v: Double, about n: Double) -> Double {
        let st = localStep(about: n)
        if rate == 1 && st == n { return jsRound(v / n) * n }
        return jsRound(v / rate / st) * st * rate
    }

    public func stepSize(about n: Double) -> Double { localStep(about: n) * rate }

    private func localStep(about n: Double) -> Double {
        let s = n / rate
        let p = pow(10, log10(s).rounded(.down))
        let m = s / p
        return (m < 1.5 ? 1 : m < 3.5 ? 2 : m < 7.5 ? 5 : 10) * p
    }

    public func scaledPrice(_ v: Double) -> Double {
        if v == 0 { return v }
        let s: Double = v < 0 ? -1 : 1
        return s * tidy(abs(v) * country.costIndex)
    }

    public var symbolTrails: Bool {
        let sy = country.currencySymbol
        return sy.count == 3 && sy.allSatisfy { $0.isUppercase && $0.isASCII } || sy == "kr" || sy == "z\u{0142}"
    }

    private func place(_ body: String, negative: Bool, sign: String) -> String {
        let sy = country.currencySymbol
        let lead = negative ? "\u{2212}" : sign
        return symbolTrails ? lead + body + "\u{00A0}" + sy : lead + sy + body
    }

    public func amount(_ n: Double) -> String {
        let v = n / rate
        return place(numbers.grouped(abs(v)), negative: jsRound(v) < 0 && abs(v) >= 0.5, sign: "")
    }

    public static func typedNumber(_ text: String) -> Double? {
        let kept: [Character] = text.filter { "0123456789.,".contains($0) }.map { $0 == "," ? "." : $0 }
        guard kept.contains(where: { $0.isNumber }) else { return nil }
        let parts = kept.split(separator: ".", omittingEmptySubsequences: false).map { String($0) }
        var whole = parts.joined()
        if parts.count > 1, let last = parts.last, (1...2).contains(last.count) { whole = parts.dropLast().joined() + "." + last }
        guard let v = Double(whole), v.isFinite else { return nil }
        return v
    }

    public func typed(_ text: String, upTo available: Double? = nil) -> Double? {
        guard let number = Currency.typedNumber(text) else { return nil }
        let value = number * rate
        guard let available, value > available, value - available <= rate / 2 else { return value }
        return available
    }

    public func fieldText(_ n: Double) -> String {
        let v = n.isFinite ? n / rate : 0
        let whole = Int64(min(max(jsRound(v), 0), 9.0e18))
        return whole > 0 ? String(whole) : ""
    }

    public func change(_ n: Double, compact useCompact: Bool = false) -> String {
        if useCompact { return compact(n, sign: "+") }
        let v = n / rate
        let rounded = jsRound(v)
        return place(numbers.grouped(abs(v)), negative: rounded < 0 && abs(v) >= 0.5, sign: rounded > 0 ? "+" : "")
    }

    public func compact(_ n: Double) -> String { compact(n, sign: "") }

    private func compact(_ n: Double, sign: String) -> String {
        let x = (n.isFinite ? n : 0) / rate
        return place(compactBody(abs(x)), negative: jsRound(x) < 0 && abs(x) >= 0.5, sign: jsRound(x) > 0 ? sign : "")
    }

    public func unitPrice(_ n: Double) -> String {
        let x = (n.isFinite ? n : 0) / rate
        guard abs(x) < 100 else { return amount(n) }
        let fixed = numbers.number(abs(x), decimals: 2)
        let isZero = (Double(String(format: "%.2f", abs(x))) ?? 0) == 0
        return place(fixed, negative: x < 0 && !isZero, sign: "")
    }

    private static let countriesByCurrencyCode: [String: Country] = {
        guard let book = try? CountryBook.bundled() else { return [:] }
        return Dictionary(book.countries.map { ($0.currencyCode, $0) }, uniquingKeysWith: { (a, _) in a })
    }()

    public static func amount(_ value: Double, code: String) -> String {
        guard let country = countriesByCurrencyCode[code] else { return NumberStyle.home.grouped(value) + "\u{00A0}" + code }
        let currency = Currency(country: country, rates: ExchangeRates())
        return currency.amount(value * currency.rate)
    }

    static let compactFrom: Double = 1000

    private func compactBody(_ a: Double) -> String {
        if a < Self.compactFrom { return numbers.grouped(a) }
        let steps: [(Double, String)] = [(1e9, "bn"), (1e6, "M"), (1e3, "k")]
        for (i, step) in steps.enumerated() {
            let scaled: Double = a / step.0
            guard scaled >= 1 else { continue }
            let text: String = numbers.trimmed(scaled, 1)
            if (Double(String(format: "%.1f", scaled)) ?? scaled) >= 1000, i > 0 { return numbers.trimmed(a / steps[i - 1].0, 1) + steps[i - 1].1 }
            return text + step.1
        }
        return numbers.grouped(a)
    }
}

public struct NumberStyle: Equatable, Sendable {
    public let group: String
    public let decimal: String
    public let percentGap: String

    public static let english = NumberStyle(group: ",", decimal: ".", percentGap: "")
    public static let continental = NumberStyle(group: "\u{00A0}", decimal: ",", percentGap: "\u{00A0}")

    public init(group: String, decimal: String, percentGap: String) {
        self.group = group
        self.decimal = decimal
        self.percentGap = percentGap
    }

    public init(home: Country) {
        let sy = home.currencySymbol
        let behind = sy.count == 3 && sy.allSatisfy { $0.isUppercase && $0.isASCII } || sy == "kr" || sy == "z\u{0142}"
        self = behind ? .continental : .english
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var stored: NumberStyle = .english

    public static var home: NumberStyle {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }

    public func grouped(_ n: Double) -> String {
        let x = n.isFinite ? n : 0
        let digits = String(Int64(min(jsRound(abs(x)), 9.0e18)))
        var out = ""
        for (i, ch) in digits.reversed().enumerated() {
            if i > 0 && i % 3 == 0 { out.append(contentsOf: group.reversed()) }
            out.append(ch)
        }
        let negative: Bool = x < 0 && jsRound(abs(x)) != 0
        return (negative ? "\u{2212}" : "") + String(out.reversed())
    }

    public func trimmed(_ d: Double, _ digits: Int) -> String {
        var t = String(format: "%.\(digits)f", d)
        if t.contains(".") {
            while t.hasSuffix("0") { t.removeLast() }
            if t.hasSuffix(".") { t.removeLast() }
        }
        return t.replacingOccurrences(of: ".", with: decimal)
    }

    public var locale: Locale { Locale(identifier: group == "," ? "en_GB" : "en_NO") }

    public func whole<T: BinaryInteger>(_ n: T) -> String { number(Double(n)) }

    public func rating(_ r: Double) -> String { number(r, decimals: 1) }

    public func number(_ x: Double, decimals: Int = 0, signed: Bool = false) -> String {
        let v = x.isFinite ? x : 0
        let fixed = String(format: "%.\(decimals)f", abs(v))
        let parts = fixed.split(separator: ".", omittingEmptySubsequences: false)
        let whole = grouped(Double(parts[0]) ?? 0)
        let body = parts.count > 1 ? whole + decimal + parts[1] : whole
        let nonZero = (Double(fixed) ?? 0) > 0
        return (nonZero ? (v < 0 ? "\u{2212}" : signed ? "+" : "") : "") + body
    }
}

extension Country {
    public func tidy(_ v: Double, fxRate: Double) -> Double { Currency.nicePrice(v / fxRate) * fxRate }
}
