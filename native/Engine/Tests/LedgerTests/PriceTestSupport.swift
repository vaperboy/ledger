import GameCore
import Businesses
import PlayerMarket
import Simulation

extension GameEngine {
    func priceTotal(_ companyID: Int) -> Double {
        SalesItems.rows(state, companyID: companyID, data: data).reduce(0) { $0 + $1.price }
    }

    func effectivePriceLevel(_ co: Company) -> Double {
        data.balance.priceLevel(multiplier: Pricing.companyPriceMultiplier(co, data.balance))
    }
}

extension GameEngine {
    mutating func startSuppliedFresh(companyID: Int) {
        update { s, _, _ in
            for c in SupplierBook.contracts(s, companyID: companyID) { SupplierBook.remove(&s, companyID: companyID, good: c.good, key: c.key) }
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) where r.detail[MarketStockDetail.quantity] != nil { _ = try? s.holdings.remove(r.ref) }
        }
    }
}
