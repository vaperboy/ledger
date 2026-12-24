import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Events
import PlayerMarket

enum BusinessBids {
    static let buyerID = "cp-buyer"
    static let buyer = OwnerRef.player(buyerID)
    static func roll(listingID: Int, week: Int) -> Double {
        let mixed = (listingID &* 2_654_435_761) ^ (week &* 40_503) ^ 0x5bd1e995
        return Double(abs(mixed) % 1000) / 1000
    }

    static func weekly(_ s: inout GameState, data: GameData) {
        guard !SaleListings.requested(s).isEmpty else { return }
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        listRequested(&s, world: &world, catalog: catalog)
        s.marketWorld = world
    }

    static func listRequested(_ s: inout GameState, world: inout MarketWorld, catalog: MarketCatalog) {
        let requested = SaleListings.requested(s)
        guard !requested.isEmpty else { return }
        SaleListings.clearRequests(&s)
        for id in requested {
            guard let company = s.company(id), company.status.isLive, !world.businessListings.values.contains(id), CompanyPackage.resaleProblem(s, companyID: id) == nil else { continue }
            let bundle = s.businessBundle(id)
            let base = s.marketBusinessValue(bundle, catalog: catalog, countryCode: company.countryCode)
            let reference = world.market.referencePrice(countryCode: company.countryCode, subject: .kind(.wholeBusiness), basePrice: base)
            let band = PriceBand.range(reference: reference)
            let price = CentRounding.cents(min(max(CompanySale.estimatedValue(s, companyID: id, data: catalog.data), band.lowerBound), band.upperBound))
            let request = ListingRequest(seller: s.playerOwner, kind: .wholeBusiness, countryCode: company.countryCode, unitPrice: price, bundle: bundle)
            switch s.marketList(request, world: &world, catalog: catalog, soldCompanyID: id) {
            case .success: s.note("The manager put \(company.name) up for sale in Marketplace for \(Int(price)).", tone: "n", companyID: id)
            case .failure: s.note("The manager could not put \(company.name) up for sale in Marketplace.", tone: "warn", companyID: id)
            }
        }
    }
}

extension GameState {
    var businessListingsLive: [(listingID: Int, companyID: Int)] {
        let today = marketToday
        let world = marketWorld
        return world.market.listings.filter { $0.kind == .wholeBusiness && $0.seller == playerOwner && $0.isLive(on: today) }.compactMap { listing in
            world.businessListings[listing.id].map { (listing.id, $0) }
        }
    }
}
