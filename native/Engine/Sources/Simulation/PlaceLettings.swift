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
    public var paidTo: String? = nil

    public var id: Int { ref.id }
}

struct CompanySpace {
    static let listedKey = "alu"

    var companyID: Int
    var property: Property
    var units: Double

    var fairMonthly: Double { CentRounding.cents(units * property.rentPerUnit * 52 / 12) }

    var unitsText: String {
        let count = Int(saturating: units.rounded())
        switch property.kind {
        case "res": return count == 1 ? "1 flat" : "\(count) flats"
        case "com": return "\(count) m\u{00B2}"
        default: return count == 1 ? "1 space" : "\(count) spaces"
        }
    }
}

extension GameState {
    func companySpace(_ ref: AssetRef) -> CompanySpace? {
        guard ref.kind == .building, let record = holdings.record(ref), record.owner == playerOwner, let companyID = record.usedBy,
              record.detail[BuildingDetail.placeKind] == nil, record.detail["rentU"] != nil else { return nil }
        let property = Property(raw: record.detail)
        let open = max(0, property.units - property.leasedUnits)
        var units = min(open, (open * property.vacancy).rounded())
        if let listed = record.detail[CompanySpace.listedKey]?.double, listed > 0,
           marketWorld.market.listings.contains(where: { $0.kind == .buildingForRent && $0.seller == playerOwner && $0.assets.first == ref && $0.isLive(on: marketToday) }) {
            units = listed
        }
        return CompanySpace(companyID: companyID, property: property, units: units)
    }

    func fairRent(building ref: AssetRef) -> Double {
        if let space = companySpace(ref) { return space.fairMonthly }
        return CentRounding.cents(marketAssetValue(ref) * MarketCatalog.fairRentShare)
    }

    mutating func letCompanySpace(_ space: CompanySpace, listing: Listing) -> Bool {
        var list = properties(ofBusiness: space.companyID)
        guard let ref = listing.assets.first, let k = list.firstIndex(where: { $0.id == ref.id }), space.units >= 1 else { return false }
        let open = max(0, list[k].units - list[k].leasedUnits)
        let taken = min(open, space.units)
        guard taken >= 1 else { return false }
        var lease = TenantLease(raw: [:])
        lease.name = "AirStay tenant"
        lease.squareMetres = taken
        lease.weeklyRentPerM2 = listing.unitPrice * 12 / 52 / space.units
        lease.untilWeek = week + max(1, (listing.leaseTermMonths ?? 1) * 52 / 12)
        list[k].vacancy = open > taken ? max(0, open * list[k].vacancy - taken) / (open - taken) : 0
        list[k].leasedUnits += taken
        list[k].leases = list[k].leases + [lease]
        setProperties(list, ofBusiness: space.companyID)
        addMessage(from: company(space.companyID)?.name ?? list[k].name, title: "Space let", body: "A tenant from AirStay took space in \(list[k].name).",
                   companyID: space.companyID, tone: "good")
        return true
    }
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
            return PlaceLettable(ref: record.ref, title: state.marketPropertyTitle(record), countryCode: country, usage: marketUsageText(record), rentBand: offered, block: block,
                                 paidTo: state.companySpace(record.ref).flatMap { state.company($0.companyID)?.name })
        }
    }

    @discardableResult
    mutating func letPlace(building: AssetRef, monthlyRent: Double, termMonths: Int) -> MarketActionResult {
        if state.floorsHeld(building) { return .refused("Floors of this building are let one by one.") }
        if let rule = state.guestRule(building: building), monthlyRent > rule.highestRent {
            return .refused(BuildRefusal.rentNobodyPays.message)
        }
        let space = state.companySpace(building)
        let result = listBuildingForRent(building: building, monthlyRent: monthlyRent, termMonths: termMonths)
        if let space, !result.isRefused { update { s, _, _ in s.setBuildingDetail(building, CompanySpace.listedKey, .number(space.units)) } }
        return result
    }
}

enum PlaceGuests {
    static let prefix = "cp-guest-"
    static let quietDays = 3

    static func guest(listingID: Int) -> OwnerRef { .player(prefix + String(listingID)) }

    static func isGuest(_ owner: OwnerRef) -> Bool {
        if case .player(let id) = owner { return id.hasPrefix(prefix) }
        return false
    }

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
            guard BusinessBids.roll(listingID: listing.id, week: s.week, seed: s.seed) < GuestRentRule.weeklyLook, let building = listing.assets.first else { continue }
            guard let fair = s.marketBasePrice(of: listing, catalog: catalog), fair > 0 else { continue }
            guard GuestRentRule(fairRent: fair).takes(listing.unitPrice, draw: BusinessBids.roll(listingID: listing.id &+ 11, week: s.week, seed: s.seed)) else { continue }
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
