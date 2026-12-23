import GameCore
import PlayerMarket

enum ListingMaintenance {
    static let renewalLeadDays = 7
    static let staleAfterDays = 14
    static let staleOverpriceShare = 0.06

    static func run(_ context: inout PlanContext) {
        let mine = context.market.liveListings
            .filter { $0.seller == context.owner }
            .sorted { $0.id < $1.id }
        for listing in mine {
            if let reference = context.market.reference(for: listing) {
                if !PriceBand.contains(listing.unitPrice, reference: reference) {
                    withdraw(listing, reason: .offerOutsideBand, in: &context)
                    continue
                }
                if isStale(listing, reference: reference, in: context) {
                    withdraw(listing, reason: .offerStale, in: &context)
                    continue
                }
            }
            keep(listing, in: &context)
        }
    }

    private static func withdraw(_ listing: Listing, reason: ComputerPlayerReason, in context: inout PlanContext) {
        context.add(.withdrawListing(listingID: listing.id), reason)
        if listing.kind == .goods, let good = listing.good {
            context.freeStock[good, default: 0] += listing.quantity
        }
    }

    private static func keep(_ listing: Listing, in context: inout PlanContext) {
        if listing.kind == .goods, let good = listing.good {
            context.offeredQuantity[good, default: 0] += listing.quantity
        }
        context.listedAssets.formUnion(listing.allAssets)
        if listing.expiresOnDay - context.today <= renewalLeadDays {
            context.add(.renewListing(listingID: listing.id), .offerNearingExpiry)
        }
    }

    private static func isStale(_ listing: Listing, reference: Double, in context: PlanContext) -> Bool {
        guard context.today - listing.listedOnDay >= staleAfterDays,
              let expected = expectedPrice(for: listing, reference: reference, in: context) else { return false }
        return listing.unitPrice > expected * (1 + staleOverpriceShare)
    }

    private static func expectedPrice(for listing: Listing, reference: Double, in context: PlanContext) -> Double? {
        let temperament = context.temperament
        switch listing.kind {
        case .goods:
            return PriceSetting.fair(reference: reference, temperament: temperament)
        case .equipmentOrVehicle:
            guard let asset = listing.assets.first,
                  let item = context.holdings.equipment.first(where: { $0.asset == asset }) else { return nil }
            return PriceSetting.nudged(value: item.value, reference: reference, temperament: temperament)
        case .buildingForRent:
            guard let asset = listing.assets.first,
                  let building = context.holdings.buildings.first(where: { $0.asset == asset }) else { return nil }
            return PriceSetting.nudged(value: building.estimatedMonthlyRent, reference: reference, temperament: temperament)
        case .buildingForSale, .plot, .plotForRent, .wholeBusiness, .businessShare:
            return nil
        }
    }
}
