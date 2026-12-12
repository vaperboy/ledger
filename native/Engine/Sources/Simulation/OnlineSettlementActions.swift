import Foundation
import GameCore
import Countries
import Businesses
import Events

public extension GameEngine {
    @discardableResult
    mutating func bookOnlineSettlements(_ items: [OnlineSettlement]) -> [String] {
        var done: [String] = []
        update { s, d, fc in
            done = OnlineSettlements.book(&s, items, data: d, handler: { (st: inout GameState, item: OnlineSettlement, amount: Double) -> Bool in
                if item.kind.hasPrefix("company_") {
                    return PlayerCompanyDeals.book(&st, item, amount: amount, data: d, context: fc)
                }
                if item.kind == "startup_release", let cid = OnlineSettlements.companyID(fromKey: item.companyKey) {
                    return CrowdStartups.bookRelease(&st, companyID: cid, amount: amount, percent: item.meta["percent"].double, stage: item.meta["stage"].int,
                                                     name: st.company(cid)?.name ?? "the startup")
                }
                if PlayerMarketRentSettlements.book(&st, item, amount: amount) { return true }
                if PlayerMarketSettlements.book(&st, item, amount: amount) { return true }
                return JointVentureSettlements.book(&st, item, amount: amount)
            })
        }
        return done
    }
}
