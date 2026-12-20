import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events
import PlayerMarket

struct BusinessHoldRecord: Equatable {
    var listingID: Int
    var key: String
    var companyID: Int
    var percent: Int
    var shares: Int
    var isWhole: Bool { percent == 0 }
}

enum BusinessHolds {
    static let holder = "Held in Marketplace"

    static func all(_ s: GameState) -> [BusinessHoldRecord] {
        (s.rest[StateKey.heldListings] ?? .null).object.compactMap { entry -> BusinessHoldRecord? in
            guard let listingID = Int(entry.key) else { return nil }
            return BusinessHoldRecord(listingID: listingID, key: entry.value["k"].string, companyID: entry.value["co"].int, percent: entry.value["pct"].int, shares: entry.value["sh"].int)
        }.sorted { $0.listingID < $1.listingID }
    }

    static func record(_ s: GameState, listingID: Int) -> BusinessHoldRecord? { all(s).first { $0.listingID == listingID } }

    static func record(_ s: GameState, key: String) -> BusinessHoldRecord? { all(s).first { $0.key == key } }

    static func store(_ s: inout GameState, _ record: BusinessHoldRecord) {
        var table: [String: JSONValue] = (s.rest[StateKey.heldListings] ?? .null).object
        table[String(record.listingID)] = .object(["k": .string(record.key), "co": .number(Double(record.companyID)), "pct": .number(Double(record.percent)), "sh": .number(Double(record.shares))])
        s.rest[StateKey.heldListings] = .object(table)
    }

    static func drop(_ s: inout GameState, listingID: Int) {
        var table: [String: JSONValue] = (s.rest[StateKey.heldListings] ?? .null).object
        table[String(listingID)] = nil
        s.rest[StateKey.heldListings] = table.isEmpty ? nil : .object(table)
    }

    static func companyID(anyStatusKey key: String, _ s: GameState) -> Int? {
        let prefix: String = "seed" + String(s.seed) + ".C"
        guard key.hasPrefix(prefix), let id = Int(key.dropFirst(prefix.count)), s.company(id) != nil else { return nil }
        return id
    }

    static func removeLocalListing(_ s: inout GameState, listingID: Int) {
        var world = s.marketWorld
        world.market.listings.removeAll { $0.id == listingID }
        world.businessListings[listingID] = nil
        s.marketWorld = world
    }

    static func transferTaxRate(_ s: GameState) -> Double { GovernmentBridge.world(s).government?.policy.transferTax ?? GovPolicy().transferTax }
}

extension GameState {
    mutating func holdListingForServer(listingID: Int) -> Bool {
        guard BusinessHolds.record(self, listingID: listingID) == nil else { return false }
        let today = marketToday
        let world = marketWorld
        guard let listing = world.market.listings.first(where: { $0.id == listingID && $0.seller == playerOwner && $0.isLive(on: today) }) else { return false }
        switch listing.kind {
        case .wholeBusiness:
            guard let companyID = world.businessListings[listingID], let i = companyIndex(companyID), companies[i].status.isLive, !companies[i].isHeldForSale else { return false }
            companies[i].heldFrom = companies[i].status
            companies[i].status = .sold
            BusinessHolds.store(&self, BusinessHoldRecord(listingID: listingID, key: GameEngine.companyKey(seed: seed, companyID: companyID), companyID: companyID, percent: 0, shares: 0))
            return true
        case .businessShare:
            guard let share = listing.bundle?.share, let i = companyIndex(share.companyID), companies[i].status.isLive else { return false }
            CapTable.normalise(&self, i)
            let total = CapTable.table(companies[i]).total
            let wanted = Int(saturating: (Double(total) * Double(share.percent) / 100).rounded())
            let moved = CapTable.sellFromYou(&self, i, shares: wanted, to: BusinessHolds.holder, paid: 0)
            guard moved > 0 else { return false }
            BusinessHolds.store(&self, BusinessHoldRecord(listingID: listingID, key: GameEngine.companyKey(seed: seed, companyID: share.companyID), companyID: share.companyID, percent: share.percent, shares: moved))
            return true
        default:
            return false
        }
    }

    mutating func restoreHold(_ record: BusinessHoldRecord) {
        guard let i = companyIndex(record.companyID) else { return }
        if record.isWhole {
            if companies[i].isHeldForSale { companies[i].status = companies[i].heldFrom ?? .open }
            companies[i].heldFrom = nil
        } else {
            CapTable.buyFromHolder(&self, i, holder: BusinessHolds.holder)
        }
    }

    mutating func releaseHold(listingID: Int) -> Bool {
        guard let record = BusinessHolds.record(self, listingID: listingID) else { return false }
        restoreHold(record)
        BusinessHolds.drop(&self, listingID: listingID)
        BusinessHolds.removeLocalListing(&self, listingID: listingID)
        return true
    }
}

public extension GameEngine {
    func heldListingKey(forLocal listingID: Int) -> String? { BusinessHolds.record(state, listingID: listingID)?.key }

    func isHeldForSale(companyID: Int) -> Bool { state.company(companyID)?.isHeldForSale == true || BusinessHolds.all(state).contains { $0.companyID == companyID } }

    @discardableResult
    mutating func holdListingForServer(localListingID: Int) -> Bool {
        var done = false
        update { s, _, _ in done = s.holdListingForServer(listingID: localListingID) }
        return done
    }

    @discardableResult
    mutating func releaseHeldListing(localListingID: Int) -> Bool {
        var done = false
        update { s, _, _ in done = s.releaseHold(listingID: localListingID) }
        return done
    }

    @discardableResult
    mutating func reconcileHeld(with mine: [(key: String, status: String)]) -> Int {
        var released = 0
        for record in BusinessHolds.all(state) {
            let status = mine.first { $0.key == record.key }?.status
            guard status == nil || status == "withdrawn" else { continue }
            if releaseHeldListing(localListingID: record.listingID) {
                released += 1
                update { s, _, _ in s.note("Your listing of \(s.company(record.companyID)?.name ?? "a business") ended. It is back in your game.", tone: "n", companyID: record.companyID) }
            }
        }
        return released
    }

    func renewDays(forLocal listingID: Int) -> Int? {
        var trial = self
        guard trial.state.marketWorld.market.listings.contains(where: { $0.id == listingID }) else { return nil }
        _ = trial.renewMarketListing(listingID)
        guard let listing = trial.state.marketWorld.market.listings.first(where: { $0.id == listingID }) else { return nil }
        return max(1, min(30, listing.expiresOnDay - trial.state.marketToday))
    }

    var computerTakesPending: [(listingID: Int, key: String)] {
        (state.rest[StateKey.computerTakes] ?? .null).array.compactMap { entry -> (listingID: Int, key: String)? in
            guard let record = BusinessHolds.record(state, listingID: entry.int) else { return nil }
            return (record.listingID, record.key)
        }
    }

    mutating func dropComputerTake(listingID: Int) {
        update { s, _, _ in ComputerTakes.drop(&s, listingID: listingID) }
    }

    @discardableResult
    mutating func completeComputerTake(listingID: Int) -> Bool {
        var done = false
        update { s, d, _ in
            ComputerTakes.drop(&s, listingID: listingID)
            guard let record = BusinessHolds.record(s, listingID: listingID) else { return }
            s.restoreHold(record)
            BusinessHolds.drop(&s, listingID: listingID)
            var world = s.marketWorld
            guard let listing = world.market.listings.first(where: { $0.id == listingID }) else { return }
            done = BusinessBids.sell(&s, listing: listing, world: &world, catalog: MarketCatalog(state: s, data: d))
            s.marketWorld = world
        }
        return done
    }
}

enum ComputerTakes {
    static func queue(_ s: inout GameState, listingID: Int) {
        var list: [JSONValue] = (s.rest[StateKey.computerTakes] ?? .null).array
        guard !list.contains(where: { $0.int == listingID }) else { return }
        list.append(.number(Double(listingID)))
        s.rest[StateKey.computerTakes] = .array(list)
    }

    static func drop(_ s: inout GameState, listingID: Int) {
        let list: [JSONValue] = (s.rest[StateKey.computerTakes] ?? .null).array.filter { $0.int != listingID }
        s.rest[StateKey.computerTakes] = list.isEmpty ? nil : .array(list)
    }
}
