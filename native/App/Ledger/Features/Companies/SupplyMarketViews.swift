import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum SupplyMarketWords {
    static func priceLevel(_ factor: Double) -> String { factor < 0.97 ? "Cheaper" : factor > 1.03 ? "Dearer" : "Usual price" }
    static func lead(_ days: Int) -> String { days <= 0 ? "Continuous" : days == 1 ? "Next day" : "\(days) days lead" }
    static func place(_ l: SupplyListing) -> String { l.country.isEmpty ? l.city : "\(l.city), \(l.country)" }
}
