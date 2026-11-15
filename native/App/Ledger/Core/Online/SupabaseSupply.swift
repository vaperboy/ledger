import Foundation
import GameCore
import Businesses
import Simulation

// One supplier offer as the server sends it: a player's company, its owner, price, quality, room and record.
struct SupplyListingRow: Decodable, Equatable {
    struct Record: Decodable, Equatable {
        var weeksTrading: Int
        var ordersTotal: Int
        var ordersOnTime: Int
        var unitsPromised: Int
        var unitsDelivered: Int
        var complaints: Int
        var disputes: Int
        var priceChanges: Int
        var cleanWeeks: Int
        var deliveredTrend: Double?
        var onTimeTrend: Double?
        var lifetimeUnits: Int
    }
    var id: String
    var ownerID: String
    var ownerName: String
    var profileCode: String
    var companyName: String
    var companyKey: String
    var tradeID: String
    var city: String
    var region: String?
    var country: String?
    var lineID: String
    var priceTier: Int
    var qualityTier: Int
    var capacityPerWeek: Int
    var leadDays: Int
    var minOrder: Int
    var termsDays: Int
    var unitPrice: Double?
    var currency: String
    var logoID: String?
    var backdropID: String?
    var isFriend: Bool
    var paused: Bool
    var stopped: Bool
    var committedUnits: Int
    var availability: String
    var record: Record
}

struct SupplyMarketRow: Decodable, Equatable {
    var listings: [SupplyListingRow]
    var marketPrices: [String: Double]?
}

struct SupplyContractRow: Decodable, Equatable {
    var id: String
    var buyerCompanyKey: String
    var lineID: String
    var listingID: String
    var supplierOwnerID: String
    var supplierName: String
    var unitsPerWeek: Int
    var need: Int?
    var unitPrice: Double?
    var endReason: String?
}

struct SupplyContractsRow: Decodable, Equatable {
    var active: [SupplyContractRow]
    var fallbacks: [SupplyContractRow]
    var asSupplier: Int
}

enum SupabaseSupply {
    // The link key every offer of the player's own or linked accounts carries, so the usual guard refuses it.
    static let ownLinkKey = "me"

    static func companyKey(_ companyID: Int) -> String { "own.\(companyID)" }

    static func isServerListing(_ id: String) -> Bool { UUID(uuidString: id) != nil }

    static func same(_ a: String, _ b: String) -> Bool { !a.isEmpty && a.lowercased() == b.lowercased() }

    // The server's offer in the shape the supplier screens already read.
    static func listing(_ r: SupplyListingRow, me: String, tradeNames: [String: String]) -> SupplyListing {
        let mine: Bool = same(r.ownerID, me)
        let rec = DeliveryRecord(weeksTrading: r.record.weeksTrading, ordersTotal: r.record.ordersTotal, ordersOnTime: r.record.ordersOnTime,
                                 unitsPromised: r.record.unitsPromised, unitsDelivered: r.record.unitsDelivered, complaints: r.record.complaints,
                                 disputes: r.record.disputes, priceChanges: r.record.priceChanges, cleanWeeks: r.record.cleanWeeks,
                                 deliveredTrend: r.record.deliveredTrend, onTimeTrend: r.record.onTimeTrend, lifetimeUnits: r.record.lifetimeUnits)
        var l = SupplyListing(id: r.id, ownerID: r.ownerID, ownerName: r.ownerName, profileCode: r.profileCode, companyName: r.companyName,
                              companyID: mine ? OnlineSettlements.companyID(fromKey: r.companyKey) : nil, tradeID: r.tradeID,
                              tradeName: tradeNames[r.tradeID] ?? r.tradeID.capitalized, city: r.city, region: r.region ?? "", lineID: r.lineID,
                              lineName: SupplyMarketCatalogue.line(r.lineID)?.name ?? r.lineID.capitalized, priceTier: min(2, max(0, r.priceTier)),
                              qualityTier: min(2, max(0, r.qualityTier)), capacityPerWeek: max(1, r.capacityPerWeek), leadDays: max(0, r.leadDays),
                              minOrder: max(1, r.minOrder), termsDays: r.termsDays,
                              linkKey: mine || r.availability == "linkedAccount" ? ownLinkKey : "owner:" + r.ownerID, record: rec, isFriend: r.isFriend,
                              paused: r.paused, stopped: r.stopped, expiresDay: r.availability == "offerEnded" ? -1 : nil,
                              committedUnits: max(0, r.committedUnits), country: r.country ?? "")
        l.logoID = r.logoID ?? ""
        l.backdropID = r.backdropID ?? ""
        return l
    }

    // Own companies come first, then the order the server ranked them in.
    static func ordered(_ list: [SupplyListing]) -> [SupplyListing] {
        list.filter { $0.companyID != nil } + list.filter { $0.companyID == nil }
    }

    // Why the server ended a deal, in the game's words. Ends the buyer made itself are not news.
    static func endReason(_ wire: String?) -> SupplyEnd? {
        switch wire {
        case "bankrupt": return .bankrupt
        case "accountDeleted": return .accountDeleted
        case "stopped": return .stopped
        case "expired": return .expired
        default: return nil
        }
    }

    // What one offer of the player's own companies looks like on the way to the server.
    static func offerParams(_ o: OwnSupplyOffer) -> [String: Any] {
        ["companyKey": companyKey(o.companyID), "companyName": String(o.companyName.trimmingCharacters(in: .whitespaces).prefix(40)), "tradeID": o.tradeID,
         "lineID": o.lineID, "capacity": min(OwnSupplyOffer.maxUnits, max(1, o.capacity)), "currency": o.currency, "city": String(o.city.prefix(60)),
         "logoID": String(o.logoID.prefix(40)), "backdropID": String(o.backdropID.prefix(40))]
    }

    // The game charges the fee for ending a deal when the player ends it, so the server's charge for the same end is not booked again.
    static func bookedAmount(_ r: OnlineSettlementRow) -> Double {
        r.kind == "supply_end_fee" && r.amount < 0 && !r.meta["lineID"].string.isEmpty ? 0 : r.amount
    }

    // The game's own words for a deal that ended on the supplier's side.
    static func fallback(_ c: SupplyContract, reason: SupplyEnd) -> SupplyFallback? {
        SupplyContracts.end([c], listingID: c.listingID, reason: reason).fallbacks.first
    }

    // Offer sizes move in steps, so a small change in a company's week does not send the offers again.
    static func steady(_ units: Int) -> Int {
        let n: Int = min(OwnSupplyOffer.maxUnits, max(1, units))
        return n < 20 ? n : n < 100 ? n / 5 * 5 : n / 25 * 25
    }

    static func offerKeys(_ offers: [OwnSupplyOffer]) -> Set<String> {
        Set(offers.map { (o: OwnSupplyOffer) -> String in "\(o.companyID):\(o.lineID):\(o.currency):\(o.tradeID):\(o.backdropID)" })
    }

    // What a supplier delivers of a week's order: all of it, or three quarters in a short week, which the less reliable have more of.
    static func delivered(of units: Int, word: DeliveryWord?, key: String) -> Int {
        guard let word else { return units }
        let miss: Double = word == .struggling ? 0.3 : word == .mostlyReliable ? 0.12 : 0.04
        return HashedRandom.first("supplyserver:short" + key) < miss ? units * 3 / 4 : units
    }
}
