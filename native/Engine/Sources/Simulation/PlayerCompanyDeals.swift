import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events
import PlayerMarket

enum PlayerCompanyDeals {
    static func companyID(listingKey key: String, _ s: GameState) -> Int? {
        let prefix: String = "seed" + String(s.seed) + ".C"
        guard key.hasPrefix(prefix), let id = Int(key.dropFirst(prefix.count)), s.company(id)?.status.isLive == true else { return nil }
        return id
    }

    static func book(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        switch item.kind {
        case "company_release": return release(&s, item, data: data, context: fc)
        case "company_purchase": return takeOver(&s, item, data: data, context: fc)
        case "company_stake_purchase": return takeStake(&s, item, data: data)
        case "company_sale", "company_stake_sale": return true
        case "company_hold_refund": return refundNote(&s, item, data: data)
        case "company_refund": return undoPurchase(&s, item, data: data, context: fc)
        case "company_sale_reversed": return takeBack(&s, item, data: data, context: fc)
        default: return false
        }
    }

    private static func fx(_ item: OnlineSettlement, _ s: GameState, _ data: GameData) -> Double { OnlineSettlements.rate(item.currency, s, data) }

    private static func sellerListing(_ s: GameState, companyID id: Int, whole: Bool) -> Listing? {
        let world = s.marketWorld
        let today = s.marketToday
        return world.market.listings.first { listing in
            guard listing.seller == s.playerOwner, listing.isLive(on: today) else { return false }
            if whole { return listing.kind == .wholeBusiness && world.businessListings[listing.id] == id }
            return listing.kind == .businessShare && listing.bundle?.share?.companyID == id
        }
    }

    private static func record(_ s: inout GameState, key: String, offer: String, _ value: JSONValue) {
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        var table: [String: JSONValue] = online[key].object
        table[offer] = value
        online[key] = .object(table)
        s.rest[StateKey.onlineSettlements] = online
    }

    private static func release(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let offer: String = item.meta["offerID"].string
        guard !offer.isEmpty else { return true }
        let rate: Double = fx(item, s, data)
        let price: Double = item.meta["price"].double * rate
        let received: Double = max(0, item.meta["received"].double * rate)
        let buyer: String = item.meta["buyer"].string.isEmpty ? "another player" : item.meta["buyer"].string
        let share: Double = item.meta["share"].isNull ? 1 : item.meta["share"].double
        let whole: Bool = share >= 0.9999
        var released = false
        if let id = companyID(listingKey: item.meta["listingKey"].string, s), let listing = sellerListing(s, companyID: id, whole: whole) {
            if whole {
                released = CompanySale.completeServerSale(&s, companyID: id, price: received, buyer: buyer, data: data, context: fc)
            } else if listing.bundle?.share?.percent == Int((share * 100).rounded()) {
                released = CompanySale.completeMarketShareSale(&s, companyID: id, percent: Int((share * 100).rounded()), price: price, received: received, buyer: buyer, context: fc)
                if released { Ledger.move(&s, received, why: "Marketplace sale") }
            }
            if released {
                var world = s.marketWorld
                world.market.listings.removeAll { $0.id == listing.id }
                world.businessListings[listing.id] = nil
                s.marketWorld = world
            }
        }
        record(&s, key: "releases", offer: offer, .bool(released))
        if !released { s.note("The sale of \(item.meta["name"].string) to \(buyer) could not go through, so the buyer is being refunded.", tone: "warn") }
        return true
    }

    private static func failBuy(_ s: inout GameState, offer: String, name: String) -> Bool {
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        online["failedBuys"] = .array(online["failedBuys"].array + [.string(offer)])
        s.rest[StateKey.onlineSettlements] = online
        s.note("\(name) could not be handed over to you, so the purchase is being undone.", tone: "warn")
        return true
    }

    private static func takeOver(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let offer: String = item.meta["offerID"].string
        let rate: Double = fx(item, s, data)
        let price: Double = item.meta["price"].double * rate
        let tax: Double = item.meta["transferTax"].double * rate
        let name: String = item.meta["name"].string
        guard item.meta["snapshot"] != .null, price > 0, !offer.isEmpty else { return failBuy(&s, offer: offer, name: name) }
        let listing: PlayerDeals.CompanyListing = PlayerDeals.listing(fromSnapshot: item.meta["snapshot"], id: item.id, ownerID: "", ownerName: item.meta["seller"].string, profileCode: "",
                                                                      linkKey: "", isFriend: false, askPrice: price, expiresDay: 0, currencyCode: item.currency)
        guard case .ok(let newID) = PlayerDeals.bookPurchase(&s, listing: listing, paid: price, data: data, context: fc) else { return failBuy(&s, offer: offer, name: listing.companyName) }
        record(&s, key: "bought", offer: offer, .number(Double(newID)))
        if tax > 0 { Payments.playerPays(&s, tax, label: "Transfer tax on \(listing.companyName)") }
        return true
    }

    private static func takeStake(_ s: inout GameState, _ item: OnlineSettlement, data: GameData) -> Bool {
        let rate: Double = fx(item, s, data)
        let price: Double = item.meta["price"].double * rate
        let tax: Double = item.meta["transferTax"].double * rate
        PlayerStakes.book(&s, id: item.meta["offerID"].string, company: item.meta["name"].string, seller: item.meta["seller"].string, share: item.meta["share"].double, paid: price, tax: tax)
        return true
    }

    private static func refundNote(_ s: inout GameState, _ item: OnlineSettlement, data: GameData) -> Bool {
        s.note("\(item.meta["name"].string) could not be handed over, so your payment of \(Int((item.meta["price"].double * fx(item, s, data)).rounded())) was returned.", tone: "warn")
        return true
    }

    private static func undoPurchase(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let offer: String = item.meta["offerID"].string
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        let held: Int = online["bought"][offer].int
        if held > 0, s.company(held)?.status.isLive == true {
            _ = CompanySale.completeServerSale(&s, companyID: held, price: 0, buyer: "the seller", data: data, context: fc)
        }
        online["bought"] = .object(online["bought"].object.filter { $0.key != offer })
        s.rest[StateKey.onlineSettlements] = online
        return true
    }

    private static func takeBack(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        guard item.meta["snapshot"] != .null else { return true }
        let price: Double = max(0, item.meta["price"].double * fx(item, s, data))
        let back: PlayerDeals.CompanyListing = PlayerDeals.listing(fromSnapshot: item.meta["snapshot"], id: item.id, ownerID: "", ownerName: "the buyer", profileCode: "", linkKey: "",
                                                                   isFriend: false, askPrice: price, expiresDay: 0, currencyCode: item.currency)
        _ = PlayerDeals.bookPurchase(&s, listing: back, paid: price, data: data, context: fc)
        return true
    }
}
