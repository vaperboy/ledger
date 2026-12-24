import GameCore

public enum MissingOfferFiller {
    public static func goodsWithoutOffer(state: MarketState, countryCode: String, essentialGoods: [GoodID], today: Int, ignoring: Set<Int> = []) -> [GoodID] {
        var offered = Set<GoodID>()
        for index in state.listings.indices where state.listings[index].kind == .goods && state.listings[index].countryCode == countryCode && state.listings[index].isLive(on: today) && !ignoring.contains(state.listings[index].id) {
            if let good = state.listings[index].good { offered.insert(good) }
        }
        return essentialGoods.filter { !offered.contains($0) }
    }

    public static func fill(state: MarketState, countryCode: String, essentialGoods: [GoodID], basePrices: [GoodID: Double], filler: OwnerRef, quantity: Int, quantities: [GoodID: Int] = [:], today: Int, ignoring: Set<Int> = []) -> MarketOutcome {
        var next = state
        for good in goodsWithoutOffer(state: state, countryCode: countryCode, essentialGoods: essentialGoods, today: today, ignoring: ignoring) {
            guard let base = basePrices[good] else { continue }
            let fair = CentRounding.cents(state.referencePrice(countryCode: countryCode, subject: .good(good), basePrice: base))
            let request = ListingRequest(seller: filler, kind: .goods, countryCode: countryCode, good: good, quantity: quantities[good] ?? quantity, unitPrice: fair)
            if case .success(let outcome) = ListingActions.list(state: next, request: request, today: today, basePrice: base) {
                next = outcome.state
            }
        }
        return MarketOutcome(state: next)
    }
}
