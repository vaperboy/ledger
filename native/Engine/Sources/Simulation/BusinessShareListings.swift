import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events
import PlayerMarket

enum BusinessShareBuyer {
    static let investorName = "A Marketplace investor"

    static func name(_ owner: OwnerRef, countries: CountryBook) -> String {
        let shown = ComputerLandlords.displayName(owner, countries: countries)
        return shown.isEmpty || owner == BusinessBids.buyer ? investorName : shown
    }
}

extension GameState {
    func liveShareListing(companyID: Int) -> Listing? {
        let today = marketToday
        return marketWorld.market.listings.first { $0.kind == .businessShare && $0.seller == playerOwner && $0.isLive(on: today) && $0.bundle?.share?.companyID == companyID }
    }

    func isListedWhole(companyID: Int) -> Bool {
        let today = marketToday
        let world = marketWorld
        return world.market.listings.contains { $0.kind == .wholeBusiness && $0.seller == playerOwner && $0.isLive(on: today) && world.businessListings[$0.id] == companyID }
    }

    func businessShareProblem(companyID: Int, percent: Int) -> String? {
        if isListedWhole(companyID: companyID) { return "It is for sale whole in Marketplace: withdraw that first." }
        if liveShareListing(companyID: companyID) != nil { return "A share of it is already for sale in Marketplace." }
        return CompanySale.shareProblem(self, companyID: companyID, percent: percent)
    }

    var businessShareListingsLive: [(listingID: Int, companyID: Int, percent: Int)] {
        let today = marketToday
        return marketWorld.market.listings.filter { $0.kind == .businessShare && $0.seller == playerOwner && $0.isLive(on: today) }.compactMap { listing in
            listing.bundle?.share.map { (listing.id, $0.companyID, $0.percent) }
        }
    }

    func businessShareWorth(companyID: Int, percent: Int, data: GameData) -> Double {
        CompanySale.estimatedValue(self, companyID: companyID, data: data) * Double(percent) / 100
    }
}

public extension GameEngine {
    func isShareListedInMarketplace(companyID: Int) -> Bool { state.liveShareListing(companyID: companyID) != nil }

    internal func businessShareBasePrice(companyID: Int, percent: Int) -> Double? {
        guard let company = state.company(companyID) else { return nil }
        let catalog = MarketCatalog(state: state, data: data)
        let whole = state.marketBusinessValue(state.businessBundle(companyID), catalog: catalog, countryCode: company.countryCode)
        return CentRounding.cents(whole * Double(percent) / 100)
    }

    func businessShareBand(companyID: Int, percent: Int) -> MarketReferenceBand? {
        guard let company = state.company(companyID), let base = businessShareBasePrice(companyID: companyID, percent: percent) else { return nil }
        return state.referenceBand(.kind(.businessShare), countryCode: company.countryCode, base: base, ageYears: 0)
    }

    func businessShareBlock(companyID: Int, percent: Int) -> String? { state.businessShareProblem(companyID: companyID, percent: percent) }
}
