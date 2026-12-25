import GameCore

enum SaleEffects {
    static func money(listing: Listing, buyer: OwnerRef, price: Double, shipping: Double) -> [MarketEffect] {
        let isRent = listing.kind.isRent
        var effects: [MarketEffect] = [
            .money(MoneyMove(from: buyer, to: listing.seller, amount: price, category: isRent ? .rent : .purchase, goods: isRent ? nil : listing.good))
        ]
        if !isRent {
            effects.append(.money(MoneyMove(from: listing.seller, to: nil, amount: SaleFee.onSale(of: price), category: .saleFee)))
        }
        if shipping > 0 {
            effects.append(.money(MoneyMove(from: buyer, to: nil, amount: shipping, category: .shipping)))
        }
        return effects
    }
}
