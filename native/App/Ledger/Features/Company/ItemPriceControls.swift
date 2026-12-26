import SwiftUI
import GameCore
import Countries
import Businesses

struct PriceCurve: Equatable, Sendable {
    var prices: [Double]
    var units: [Double]
    var unitCost: Double
    var market: Double
    var lo: Double
    var hi: Double

    func units(at price: Double) -> Double {
        guard prices.count > 1, let first = prices.first, let last = prices.last else { return units.first ?? 0 }
        if price <= first { return units[0] }
        if price >= last { return units[units.count - 1] }
        let span: Double = (last - first) / Double(prices.count - 1)
        let f: Double = (price - first) / max(span, 1e-12)
        let i: Int = min(Int(f), prices.count - 2)
        let t: Double = f - Double(i)
        return units[i] + (units[i + 1] - units[i]) * t
    }
}

enum ItemPriceWords {
    static func units(_ u: Double) -> String {
        if u <= 0 { return "0" }
        if u == u.rounded() { return NumberStyle.home.number(u, decimals: 0) }
        if u < 0.1 { return "< 0.1" }
        let t: String = NumberStyle.home.number(u, decimals: u >= 10 ? 0 : 1)
        return t.hasSuffix(".0") ? String(t.dropLast(2)) : t
    }

    static func step(market: Double, cur: Currency) -> Double {
        let cent: Double = 0.01 * cur.rate
        let shown: Double = max(market * 0.02, cent) / cur.rate
        let mag: Double = pow(10, floor(log10(shown)))
        let lead: Double = shown / mag
        let nice: Double = lead < 1.5 ? 1 : (lead < 3.5 ? 2 : (lead < 7.5 ? 5 : 10))
        return max(cent, nice * mag * cur.rate)
    }
}
