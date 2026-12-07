import Foundation
import GameCore
import Businesses
import Simulation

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
    var generosity: String?
    var signedAt: Date?
    var endsAt: Date?
    var endReason: String?
}

struct DeskAnswerRow: Decodable, Equatable {
    var status: String
}

struct SupplyContractsRow: Decodable, Equatable {
    var active: [SupplyContractRow]
    var fallbacks: [SupplyContractRow]
    var asSupplier: Int
}

enum SupabaseSupply {
    static let ownLinkKey = "me"

    static func companyKey(_ companyID: Int) -> String { "own.\(companyID)" }

    static func isServerListing(_ id: String) -> Bool { UUID(uuidString: id) != nil }

    static func same(_ a: String, _ b: String) -> Bool { !a.isEmpty && a.lowercased() == b.lowercased() }

    static func factor(price: Double?, currency: String, market: [String: Double]) -> Double {
        guard let price, let base = market[currency], base > 0 else { return 1 }
        return min(2, max(0.5, (price / base * 100).rounded() / 100))
    }

    static func listing(_ r: SupplyListingRow, me: String, tradeNames: [String: String], market: [String: Double]) -> SupplyListing {
        let mine: Bool = same(r.ownerID, me)
        let rec = DeliveryRecord(weeksTrading: r.record.weeksTrading, ordersTotal: r.record.ordersTotal, ordersOnTime: r.record.ordersOnTime,
                                 unitsPromised: r.record.unitsPromised, unitsDelivered: r.record.unitsDelivered, complaints: r.record.complaints,
                                 disputes: r.record.disputes, priceChanges: r.record.priceChanges, cleanWeeks: r.record.cleanWeeks,
                                 deliveredTrend: r.record.deliveredTrend, onTimeTrend: r.record.onTimeTrend, lifetimeUnits: r.record.lifetimeUnits)
        var l = SupplyListing(id: r.id, ownerID: r.ownerID, ownerName: r.ownerName, profileCode: r.profileCode, companyName: r.companyName,
                              companyID: mine ? OnlineSettlements.companyID(fromKey: r.companyKey) : nil, tradeID: r.tradeID,
                              tradeName: tradeNames[r.tradeID] ?? r.tradeID.capitalized, city: r.city, region: r.region ?? "", lineID: r.lineID,
                              lineName: SupplyMarketCatalogue.line(r.lineID)?.name ?? r.lineID.capitalized,
                              unitFactor: factor(price: r.unitPrice, currency: r.currency, market: market), capacityPerWeek: max(1, r.capacityPerWeek), leadDays: max(0, r.leadDays),
                              minOrder: max(1, r.minOrder), termsDays: r.termsDays,
                              linkKey: mine || r.availability == "linkedAccount" ? ownLinkKey : "owner:" + r.ownerID, record: rec, isFriend: r.isFriend,
                              paused: r.paused, stopped: r.stopped, expiresDay: r.availability == "offerEnded" ? -1 : nil,
                              committedUnits: max(0, r.committedUnits), country: r.country ?? "")
        l.companyKey = r.companyKey
        l.logoID = r.logoID ?? ""
        l.backdropID = r.backdropID ?? ""
        return l
    }

    static func ordered(_ list: [SupplyListing]) -> [SupplyListing] {
        list.filter { $0.companyID != nil } + list.filter { $0.companyID == nil }
    }

    static func endReason(_ wire: String?) -> SupplyEnd? {
        switch wire {
        case "bankrupt": return .bankrupt
        case "accountDeleted": return .accountDeleted
        case "stopped": return .stopped
        case "expired": return .expired
        default: return nil
        }
    }

    static func offerParams(_ o: OwnSupplyOffer) -> [String: Any] {
        var params: [String: Any] = ["companyKey": companyKey(o.companyID), "companyName": String(o.companyName.trimmingCharacters(in: .whitespaces).prefix(40)), "tradeID": o.tradeID,
                                     "lineID": o.lineID, "capacity": min(OwnSupplyOffer.maxUnits, max(1, o.capacity)), "currency": o.currency, "city": String(o.city.prefix(60)),
                                     "logoID": String(o.logoID.prefix(40)), "backdropID": String(o.backdropID.prefix(40))]
        if o.unitValue > 0 { params["unitValue"] = o.unitValue }
        return params
    }

    static func bookedAmount(_ r: OnlineSettlementRow) -> Double {
        r.kind == "supply_end_fee" && r.amount < 0 && !r.meta["lineID"].string.isEmpty ? 0 : r.amount
    }

    static func fallback(_ c: SupplyContract, reason: SupplyEnd) -> SupplyFallback? {
        SupplyContracts.end([c], listingID: c.listingID, reason: reason).fallbacks.first
    }

    static func steady(_ units: Int) -> Int {
        let n: Int = min(OwnSupplyOffer.maxUnits, max(1, units))
        return n < 20 ? n : n < 100 ? n / 5 * 5 : n / 25 * 25
    }

    static func offerKeys(_ offers: [OwnSupplyOffer]) -> Set<String> {
        Set(offers.map { (o: OwnSupplyOffer) -> String in "\(o.companyID):\(o.lineID):\(o.currency):\(o.tradeID):\(o.backdropID)" })
    }

    static func delivered(of units: Int, word: DeliveryWord?, key: String) -> Int {
        guard let word else { return units }
        let miss: Double = word == .struggling ? 0.3 : word == .mostlyReliable ? 0.12 : 0.04
        return HashedRandom.first("supplyserver:short" + key) < miss ? units * 3 / 4 : units
    }
}
