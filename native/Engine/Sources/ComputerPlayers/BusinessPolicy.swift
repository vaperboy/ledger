import PlayerMarket

enum BusinessPolicy {
    static let driftTolerance = 0.05

    static func run(_ context: inout PlanContext) {
        guard context.has(.businessOperator) else { return }
        repriceBusinesses(&context)
        rentPremises(&context)
    }

    private static func repriceBusinesses(_ context: inout PlanContext) {
        for business in context.holdings.businesses.sorted(by: { $0.id < $1.id }) {
            let target = max(business.costFloor, CentRounding.cents(business.marketPrice * (1 + context.temperament.priceNudge)))
            guard target > 0, abs(business.price - target) / target > driftTolerance else { continue }
            context.add(.setBusinessPrice(businessID: business.id, unitPrice: target), .businessPriceDrift)
        }
    }

    private static func rentPremises(_ context: inout PlanContext) {
        guard context.holdings.premisesWanted,
              let reference = context.market.kindReferencePrices[.buildingForRent] else { return }
        let offers = context.market.liveListings
            .filter { $0.kind == .buildingForRent && $0.seller != context.owner && $0.unitPrice <= reference && context.boughtQuantity[$0.id] == nil }
            .sorted { ($0.unitPrice, $0.id) < ($1.unitPrice, $1.id) }
        guard let offer = offers.first, context.spendableCash >= offer.unitPrice * 2 else { return }
        context.boughtQuantity[offer.id] = 1
        context.cashLeft -= offer.unitPrice
        context.add(.buyListing(listingID: offer.id, quantity: 1), .premisesForBusiness)
    }
}
