import Foundation
import GameCore
import Finance
import PlayerMarket
import Businesses

extension GameState {
    func marketCash(of owner: OwnerRef, world: MarketWorld) -> Double {
        if owner == playerOwner { return cash }
        guard case .player(let id) = owner else { return 0 }
        return world.computerCash[id] ?? 0
    }

    mutating func applyMarketMove(_ move: MoneyMove, world: inout MarketWorld) {
        let amount = CentRounding.cents(move.amount)
        guard amount > 0 else { return }
        adjustMarketCash(move.from, by: -amount, label: Self.marketLabel(move.category, paying: true, goods: move.goods), world: &world)
        if let to = move.to {
            adjustMarketCash(to, by: amount, label: Self.marketLabel(move.category, paying: false, goods: move.goods), world: &world)
        } else if move.category == .shipping {
            world.shippingPaid += amount
        } else {
            world.feesPaid += amount
        }
    }

    mutating func adjustMarketCash(_ owner: OwnerRef, by amount: Double, label: String, world: inout MarketWorld) {
        if owner == playerOwner {
            Ledger.move(&self, amount, why: label)
            Ledger.mergeSameDayLine(&self)
        } else if case .player(let id) = owner {
            world.computerCash[id, default: 0] += amount
        }
    }

    static func marketLabel(_ category: MoneyCategory, paying: Bool, goods: GoodID? = nil) -> String {
        switch category {
        case .purchase:
            if let name = goods.flatMap({ GoodsMarket.good($0)?.name }) { return paying ? "\(name) bought" : "\(name) sold" }
            return paying ? "Marketplace purchase" : "Marketplace sale"
        case .saleFee: return "Marketplace fee"
        case .shipping: return "Marketplace shipping"
        case .rent: return paying ? "Rent paid" : "Rent received"
        }
    }
}
