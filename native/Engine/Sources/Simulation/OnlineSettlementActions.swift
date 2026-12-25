import Foundation
import GameCore
import Countries
import Businesses
import Events

public extension GameEngine {
    mutating func releaseAcknowledgedSettlements(_ ids: [String]) {
        update { s, _, _ in OnlineSettlements.release(&s, ids: ids) }
    }

    @discardableResult
    mutating func bookOnlineSettlements(_ items: [OnlineSettlement]) -> [String] {
        var done: [String] = []
        update { s, d, fc in
            done = OnlineSettlements.book(&s, items, data: d, handler: { (st: inout GameState, item: OnlineSettlement, amount: Double) -> Bool in
                if item.kind == "offer_note" {
                    st.addMessage(from: "Offers", title: item.meta["title"].string, body: item.label, tone: item.meta["tone"].string)
                    return true
                }
                if item.kind.hasPrefix("city_") {
                    return CitySettlements.book(&st, item, amount: amount, data: d)
                }
                if item.kind.hasPrefix("company_") {
                    return PlayerCompanyDeals.book(&st, item, data: d, context: fc)
                }
                if st.receiveExport(item, amount: amount, data: d) { return true }
                if AgencySettlements.book(&st, item, data: d) { return true }
                if HomeSettlements.book(&st, item, data: d) { return true }
                if PlayerMarketRentSettlements.book(&st, item, amount: amount) { return true }
                if PlayerMarketSettlements.book(&st, item, amount: amount) { return true }
                return JointVentureSettlements.book(&st, item, amount: amount)
            })
        }
        return done
    }
}
