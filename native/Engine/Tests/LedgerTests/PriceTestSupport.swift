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

extension GameState {
    func suppliedStockCost(businessID: Int) -> Double {
        holdings.held(by: playerOwner, kind: .stockLot)
            .filter { $0.detail[MarketStockDetail.business]?.int == businessID }
            .reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) * ($1.detail[MarketStockDetail.unitCost]?.double ?? 0) }
    }

    func carryingValue(of businessID: Int) -> Double {
        (company(businessID)?.inventory ?? 0) - suppliedStockCost(businessID: businessID)
    }
}
