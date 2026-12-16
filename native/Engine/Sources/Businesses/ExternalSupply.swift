import Foundation
import GameCore

public enum ExternalSupply {
    public struct Offer: Equatable, Sendable {
        public var good: GoodID
        public var unitsPerWeek: Double
        public var unitPrice: Double
    }

    static let sells: [String: (good: String, perTicket: Double)] = [
        "law": ("legal", 1), "acctfirm": ("accounting", 1), "mktg": ("marketing", 1), "staffing": ("tempstaff", 1), "security": ("guards", 1),
        "power": ("power", 1), "oilgas": ("fuel", 1.0 / 159), "salmon": ("salmon", 0.001),
    ]

    public static let contractShare = 0.5

    public static func contractedUnits(_ s: GameState, _ co: Company) -> Double {
        let id = "co:" + String(co.id)
        return Double(SupplierBook.contracts(s).filter { $0.sellerID == id }.reduce(0) { $0 + $1.unitsPerWeek })
    }

    public static func replacedDemand(_ s: GameState, _ co: Company, demand: Double) -> Double {
        min(contractedUnits(s, co), max(0, demand) * contractShare)
    }

    public static func good(of tradeID: String) -> GoodID? { sells[tradeID].map { GoodID(rawValue: $0.good) } }

    public static func serviceCapacity(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        co.hasLastWeek && co.lastWeek.capacity > 0 ? co.lastWeek.capacity : CapacityModel.compute(co, bd, w).capacity
    }

    public static func offer(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World) -> Offer? {
        guard co.status == .open, let line = sells[bd.id] else { return nil }
        let ticket = Pricing.ticket(co, bd, w)
        let price = ticket * line.perTicket
        let last = co.lastWeek
        let units: Double
        switch bd.id {
        case "power", "oilgas", "salmon":
            units = last.units * contractShare / max(0.000001, line.perTicket)
        default:
            units = serviceCapacity(co, bd, w) * bd.businessShare * contractShare
        }
        guard units > 0, price > 0 else { return nil }
        return Offer(good: GoodID(rawValue: line.good), unitsPerWeek: units.rounded(.down), unitPrice: price)
    }
}
