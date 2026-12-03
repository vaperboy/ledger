import Foundation
import Countries

enum NetWorthAxis {
    static let lineCount = 4

    private static let units: [(size: Double, suffix: String)] = [(1e9, "bn"), (1e6, "M"), (1e3, "k"), (1, "")]

    static func labels(low: Double, high: Double, currency: Currency) -> [String] {
        let bottomValue: Double = low.isFinite ? low : 0
        let topValue: Double = high.isFinite ? max(high, bottomValue) : bottomValue
        let pad: Double = max(topValue - bottomValue, abs(topValue) * 0.002, 1) * 0.08
        let top: Double = topValue + pad
        let bottom: Double = bottomValue - pad
        let rate: Double = max(currency.rate, 0.000001)
        let local: [Double] = (0..<lineCount).map { (i: Int) -> Double in
            (top - (top - bottom) * Double(i) / Double(lineCount - 1)) / rate
        }
        let largest: Double = local.map { (v: Double) -> Double in abs(v) }.max() ?? 0
        let unit = units.first { (u: (size: Double, suffix: String)) -> Bool in largest >= u.size } ?? units[units.count - 1]
        for decimals in 0...2 {
            let texts: [String] = local.map { (v: Double) -> String in
                text(v, body: NumberStyle.home.number(abs(v) / unit.size, decimals: decimals) + unit.suffix, currency: currency)
            }
            if Set(texts).count == texts.count { return texts }
        }
        return local.map { (v: Double) -> String in text(v, body: NumberStyle.home.grouped(abs(v)), currency: currency) }
    }

    private static func text(_ v: Double, body: String, currency: Currency) -> String {
        let sign: String = v < 0 && abs(v) >= 0.5 ? "\u{2212}" : ""
        let symbol: String = currency.country.currencySymbol
        return currency.symbolTrails ? sign + body + "\u{00A0}" + symbol : sign + symbol + body
    }
}
