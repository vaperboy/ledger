import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum SupplyMarketWords {
    static func priceLevel(_ factor: Double) -> String { factor < 0.97 ? "Cheaper" : factor > 1.03 ? "Dearer" : "Usual price" }
    static func priceGap(_ factor: Double) -> String {
        let percent: Int = Int(((factor - 1) * 100).rounded())
        if percent == 0 { return "Market price" }
        return percent < 0 ? "\(-percent)% under market" : "\(percent)% over market"
    }
    static func lead(_ days: Int) -> String { days <= 0 ? "Continuous" : days == 1 ? "Next day" : "\(days) days lead" }
    static func place(_ l: SupplyListing) -> String { l.country.isEmpty ? l.city : "\(l.city), \(l.country)" }
}
