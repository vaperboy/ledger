import Foundation
import GameCore
import Finance
import Production

public enum ServiceHelp {
    public static let payLabel = "Outside help"
    public static let refundLabel = "Unused bought hours paid back"

    public static func isService(_ good: GoodID) -> Bool { GoodsMarket.good(good)?.kind == .service }

    struct Bought {
        var units = 0.0
        var billed = 0.0
        var paid = 0.0
    }

    static func use(_ s: inout GameState, companyID: Int, good: GoodID, units: Double, _ w: World) -> Bought {
        guard units > 0, let co = s.company(companyID),
              let contract = SupplierBook.contracts(s, companyID: companyID, good: good).first, let seller = contract.sellerID else { return Bought() }
        var listed = contract.unitPrice
        var capacity = Double(contract.unitsPerWeek)
        let own = seller.hasPrefix(GameState.externalPrefix) ? Int(seller.dropFirst(GameState.externalPrefix.count)).flatMap { s.company($0) } : nil
        if seller.hasPrefix(GameState.externalPrefix) {
            guard let own, let bd = w.catalog[own.type], let offer = ExternalSupply.offer(s, own, bd, w), offer.good == good else { return Bought() }
            listed = offer.unitPrice
            let limit = SupplierRules.clientLimit(capacity: Int(offer.unitsPerWeek), order: max(1, contract.unitsPerWeek))
            capacity = min(capacity, offer.unitsPerWeek) * SupplierRules.overbookedShare(limit: limit, clients: SupplierBook.clients(s, sellerID: seller))
        }
        let taken = min(units, capacity)
        guard taken > 0, listed > 0 else { return Bought() }
        let price = SupplierRules.cents(listed * (1 - SupplierBook.groupRate(s, companyID: companyID, good: good)))
        let cost = SupplierRules.cents(price * taken)
        var bought = Bought(units: taken)
        if let own {
            Payments.companyPays(&s, companyID: companyID, amount: cost, category: "oth", label: payLabel)
            Payments.companyReceives(&s, companyID: own.id, amount: cost, category: "rev", label: "Help sold to a business of yours")
            GoodsMarket.offered(&s, good, co.countryCode, units: taken)
            bought.paid = jsRound(cost)
        } else {
            bought.billed = cost
        }
        GoodsMarket.bought(&s, good, co.countryCode, units: taken)
        SupplierBook.noteDelivery(&s, contract, units: Int(taken.rounded(.up)))
        let week = s.week
        SupplierBook.update(&s, companyID: companyID, good: good, key: contract.key) {
            $0.lastDeliveryWeek = week
            $0.delivered += Int(taken.rounded(.up))
            $0.spent += cost
            $0.saved += max(0, listed - price) * taken
        }
        return bought
    }

    public static func cashOutStock(_ s: inout GameState) {
        let held = s.holdings.held(by: s.playerOwner, kind: .stockLot).filter {
            isService(GoodID(rawValue: $0.detail[MarketStockDetail.good]?.string ?? ""))
        }.sorted { $0.ref.id < $1.ref.id }
        for lot in held {
            let value = (lot.detail[MarketStockDetail.quantity]?.double ?? 0) * (lot.detail[MarketStockDetail.unitCost]?.double ?? 0)
            guard (try? s.holdings.remove(lot.ref)) != nil, value > 0 else { continue }
            if let id = lot.detail[MarketStockDetail.business]?.int, let i = s.companyIndex(id) {
                s.companies[i].inventory = max(0, s.companies[i].inventory - value)
                AccountingLedger.note(category: "cogs", label: refundLabel)
                Ledger.moveRaw(&s, value, businessID: id)
            } else {
                Ledger.move(&s, value, why: refundLabel)
            }
        }
    }
}

extension GameState {
    package static var externalPrefix: String { "co:" }
}
