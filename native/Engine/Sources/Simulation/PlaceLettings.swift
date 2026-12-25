import Foundation
import GameCore
import Businesses
import Events
import PlayerMarket

public struct PlaceLettable: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var title: String
    public var countryCode: String
    public var usage: String
    public var rentBand: MarketReferenceBand
    public var block: String?

    public var id: Int { ref.id }
}

public extension GameEngine {
    func placeLettables() -> [PlaceLettable] {
        state.holdings.held(by: state.playerOwner, kind: .building).sorted { $0.ref.id < $1.ref.id }.compactMap { record -> PlaceLettable? in
            guard let rent = marketReference(asset: record.ref, rent: true) else { return nil }
            let country = state.marketCountry(of: record.ref)
            let band = state.referenceBand(.kind(.buildingForRent), countryCode: country, base: rent.referencePrice, ageYears: 0)
            var offered = band
            let highest = state.guestRule(building: record.ref)?.highestRent ?? band.highestPrice
            offered.highestPrice = max(band.lowestPrice, min(band.highestPrice, highest))
            var trial = self
            var block: String?
            if case .refused(let text) = trial.letPlace(building: record.ref, monthlyRent: min(band.referencePrice, offered.highestPrice), termMonths: 12) { block = text }
            return PlaceLettable(ref: record.ref, title: state.marketPropertyTitle(record), countryCode: country, usage: marketUsageText(record), rentBand: offered, block: block)
        }
    }

    @discardableResult
    mutating func letPlace(building: AssetRef, monthlyRent: Double, termMonths: Int) -> MarketActionResult {
        if state.floorsHeld(building) { return .refused("Floors of this building are let one by one.") }
        if let rule = state.guestRule(building: building), monthlyRent > rule.highestRent {
            return .refused(BuildRefusal.rentNobodyPays.message)
        }
        return listBuildingForRent(building: building, monthlyRent: monthlyRent, termMonths: termMonths)
    }
}

enum PlaceGuests {
    static let prefix = "cp-guest-"
    static let quietDays = 3

    static func guest(listingID: Int) -> OwnerRef { .player(prefix + String(listingID)) }

    static func weekly(_ s: inout GameState, data: GameData) {
        let me = s.playerOwner
        let hasListing = s.marketWorld.market.listings.contains { $0.kind.isRent && $0.seller == me }
        let hasLease = s.leases.contains { $0.landlord == me && $0.tenant != me }
        guard hasListing || hasLease else { return }
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        if hasListing { rentOut(&s, world: &world, catalog: catalog) }
        topUp(&s, world: &world)
        s.settleMarketLeases(world: &world)
        clearEmptyGuests(s, world: &world)
        s.marketWorld = world
    }

    static func rentOut(_ s: inout GameState, world: inout MarketWorld, catalog: MarketCatalog) {
        let today = s.marketToday
        let open = world.market.listings.filter { $0.kind.isRent && $0.seller == s.playerOwner && $0.isLive(on: today) && today - $0.listedOnDay >= quietDays }
        for listing in open.sorted(by: { $0.id < $1.id }) {
            guard BusinessBids.roll(listingID: listing.id, week: s.week) < GuestRentRule.weeklyLook, let building = listing.assets.first else { continue }
            guard let fair = s.marketBasePrice(of: listing, catalog: catalog), fair > 0 else { continue }
            guard GuestRentRule(fairRent: fair).takes(listing.unitPrice, draw: BusinessBids.roll(listingID: listing.id &+ 11, week: s.week)) else { continue }
            let guest = guest(listingID: listing.id)
            guard case .player(let guestID) = guest else { continue }
            world.computerCash[guestID, default: 0] += listing.unitPrice * 2
            _ = s.marketBuy(listingID: listing.id, buyer: guest, quantity: nil, buyerCountryCode: listing.countryCode, world: &world, catalog: catalog)
        }
    }

    static func topUp(_ s: inout GameState, world: inout MarketWorld) {
        let today = s.marketToday
        for lease in s.leases where lease.landlord == s.playerOwner {
            guard case .player(let id) = lease.tenant, id.hasPrefix(prefix), lease.nextRentDueDay - today <= 7 else { continue }
            world.computerCash[id] = max(world.computerCash[id] ?? 0, lease.monthlyRent)
        }
    }

    static func clearEmptyGuests(_ s: GameState, world: inout MarketWorld) {
        let live = Set(s.leases.compactMap { lease -> String? in
            if case .player(let id) = lease.tenant { return id }
            return nil
        })
        for key in world.computerCash.keys where key.hasPrefix(prefix) && !live.contains(key) { world.computerCash[key] = nil }
    }
}
