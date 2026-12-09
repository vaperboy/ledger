import GameCore

public enum MissingOfferFiller {
    public static func goodsWithoutOffer(state: MarketState, countryCode: String, essentialGoods: [GoodID], today: Int) -> [GoodID] {
        essentialGoods.filter { good in
            !state.listings.contains { $0.kind == .goods && $0.good == good && $0.countryCode == countryCode && $0.isLive(on: today) }
        }
    }

    public static func fill(state: MarketState, countryCode: String, essentialGoods: [GoodID], basePrices: [GoodID: Double], filler: OwnerRef, quantity: Int, today: Int) -> MarketOutcome {
        var next = state
        for good in goodsWithoutOffer(state: state, countryCode: countryCode, essentialGoods: essentialGoods, today: today) {
            guard let base = basePrices[good] else { continue }
            let fair = CentRounding.cents(state.referencePrice(countryCode: countryCode, subject: .good(good), basePrice: base))
            let request = ListingRequest(seller: filler, kind: .goods, countryCode: countryCode, good: good, quantity: quantity, unitPrice: fair)
            if case .success(let outcome) = ListingActions.list(state: next, request: request, today: today, basePrice: base) {
                next = outcome.state
            }
        }
        return MarketOutcome(state: next)
    }
}
