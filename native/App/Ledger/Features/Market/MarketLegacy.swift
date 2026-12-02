import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum MarketFormat {
    static func percent(_ share: Double, decimals: Int = 1) -> String {
        let v: Double = share * 100
        let body: String = String(format: "%.\(decimals)f%%", abs(v))
        return (v >= 0 ? "+" : "\u{2212}") + body
    }

    static func money(_ v: Double, _ cur: Currency) -> String {
        (v >= 0 ? "+" : "\u{2212}") + cur.tidyShort(abs(v))
    }

    static func points(_ v: Double) -> String {
        (v >= 0 ? "+" : "\u{2212}") + String(format: "%.1f pts", abs(v))
    }
}
