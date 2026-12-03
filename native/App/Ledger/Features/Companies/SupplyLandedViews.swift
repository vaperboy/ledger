import Foundation
import Businesses
import Simulation

enum SupplyLandedBasis {
    static let neutralWeekly = 2000.0
    static let compareUnits = 20

    static func rows(_ e: GameEngine, companyID: Int, listings: [SupplyListing], weekly: Double?, units: Int = compareUnits) -> [SupplyLanded.Row] {
        let spend: Double = (weekly ?? 0) > 0 ? (weekly ?? 0) : neutralWeekly
        return e.playerSupplyLanded(companyID: companyID, listings: listings, weeklyMarketSpend: spend, units: units)
    }

    static func lookup(_ rows: [SupplyLanded.Row]) -> [String: SupplyLanded.Row] {
        Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
}
