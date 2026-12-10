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

    public func format(_ n: Double, plain: Bool = false) -> String {
        let v = n / rate
        let neg = jsRound(v) < 0 && abs(v) >= 0.5
        return (neg ? "\u{2212}" : "") + (plain ? "" : country.currencyCode + " ") + NumberStyle.continental.grouped(v)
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

    public func display(_ n: Double, signed: Bool = false) -> String {
        let v = n / rate
        let rounded = jsRound(v)
        return place(numbers.grouped(abs(v)), negative: rounded < 0 && abs(v) >= 0.5, sign: signed && rounded > 0 ? "+" : "")
    }

    public func short(_ n: Double, signed: Bool = false) -> String {
        let x = (n.isFinite ? n : 0) / rate
        return place(shortBody(abs(x)), negative: jsRound(x) < 0 && abs(x) >= 0.5, sign: signed && jsRound(x) > 0 ? "+" : "")
    }

    public func priced(_ n: Double, signed: Bool = false) -> String {
        let x = (n.isFinite ? n : 0) / rate
        guard abs(x) < 100 else { return short(n, signed: signed) }
        let fixed = numbers.number(abs(x), decimals: 2)
        let isZero = (Double(String(format: "%.2f", abs(x))) ?? 0) == 0
        return place(fixed, negative: x < 0 && !isZero, sign: signed && x > 0 && !isZero ? "+" : "")
    }

    private func shortBody(_ a: Double) -> String {
        if a >= 1e9 { return numbers.trimmed(a / 1e9, 2) + "bn" }
        if a >= 1e6 { return numbers.trimmed(a / 1e6, a >= 1e7 ? 1 : 2) + "M" }
        if a >= 1e4 { return String(Int64(jsRound(a / 1e3))) + "k" }
        return numbers.grouped(a)
    }

    public func percent(_ x: Double, decimals: Int = 1, signed: Bool = false) -> String {
        numbers.percent(x, decimals: decimals, signed: signed)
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
        return String(out.reversed())
    }

    public func trimmed(_ d: Double, _ digits: Int) -> String {
        var t = String(format: "%.\(digits)f", d)
        if t.contains(".") {
            while t.hasSuffix("0") { t.removeLast() }
            if t.hasSuffix(".") { t.removeLast() }
        }
        return t.replacingOccurrences(of: ".", with: decimal)
    }

    public func number(_ x: Double, decimals: Int = 0, signed: Bool = false) -> String {
        let v = x.isFinite ? x : 0
        let fixed = String(format: "%.\(decimals)f", abs(v))
        let parts = fixed.split(separator: ".", omittingEmptySubsequences: false)
        let whole = grouped(Double(parts[0]) ?? 0)
        let body = parts.count > 1 ? whole + decimal + parts[1] : whole
        let nonZero = (Double(fixed) ?? 0) > 0
        return (nonZero ? (v < 0 ? "\u{2212}" : signed ? "+" : "") : "") + body
    }

    public func percent(_ x: Double, decimals: Int = 1, signed: Bool = false) -> String {
        let v = (x.isFinite ? x : 0) * 100
        let fixed = String(format: "%.\(decimals)f", abs(v))
        let isZero = (Double(fixed) ?? 0) == 0
        let sign = isZero ? "" : v < 0 ? "\u{2212}" : signed ? "+" : ""
        return sign + fixed.replacingOccurrences(of: ".", with: decimal) + percentGap + "%"
    }

    public func percentPoints(_ x: Double, decimals: Int = 1, signed: Bool = false) -> String {
        percent(x / 100, decimals: decimals, signed: signed)
    }
}

extension Country {
    public func tidy(_ v: Double, fxRate: Double) -> Double { Currency.nicePrice(v / fxRate) * fxRate }
}
