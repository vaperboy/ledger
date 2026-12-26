import Foundation
import Countries
import Simulation

struct LookListing: Decodable, Equatable, Identifiable, Sendable {
    struct Bid: Decodable, Equatable, Sendable { var bidder: String; var amount: Int; var at: Double }
    var id: String
    var look: String
    var method: String
    var status: String
    var mine: Bool
    var seller: String
    var price: Int
    var start: Int
    var minimum: Int?
    var maximum: Int?
    var leading: Bool
    var won: Bool
    var bidIn: Bool
    var bids: Int
    var ladder: [Bid]
    var fee: Int
    var createdAt: Double
    var endsAt: Double

    var isAuction: Bool { method == "auction" }
    func isLive(at now: Double) -> Bool { status == "live" && endsAt > now }
}

struct LookOwned: Decodable, Equatable, Identifiable, Sendable {
    var look: String
    var since: Double
    var from: String
    var state: String
    var until: Double?
    var id: String { look }
}

struct LookMarketRead: Decodable, Equatable, Sendable {
    var now: Double
    var me: String
    var listings: [LookListing]
    var names: [String: String]
    var own: [LookOwned]
    var freeGold: Int
    var feePercent: Double
    var days: Int
    var holdDays: Int
}

struct LookPriceRead: Decodable, Equatable, Sendable {
    var look: String
    var price: Int
    var estimated: Bool
    var sales: Int
    var days: Int
    var low: Int?
    var high: Int?
    var trend: Int?
    var floor: Int
    var ceiling: Int
    var feePercent: Double
}

extension SupabaseOnlineService {
    func lookMarket() async throws -> Data { try await rpcData("look_market") }
    func lookPrice(_ look: String) async throws -> Data { try await rpcData("look_price", ["p_look": look], read: true) }

    func lookList(_ look: String, price: Int, hours: Int?, request: String) async throws -> Data {
        let length: Any = hours.map { (h: Int) -> Any in h } ?? NSNull()
        return try await rpcData("look_list", ["p_look": look, "p_price": price, "p_method": hours == nil ? "price" : "auction", "p_hours": length, "p_request": request])
    }

    func lookCancel(_ listing: String, request: String) async throws -> Data { try await rpcData("look_cancel", ["p_listing": listing, "p_request": request]) }

    func lookBuy(_ listing: String, seen: Int, request: String) async throws -> Data {
        try await rpcData("look_buy", ["p_listing": listing, "p_seen": seen, "p_request": request])
    }

    func lookBid(_ listing: String, amount: Int, request: String) async throws -> Data {
        try await rpcData("look_bid", ["p_listing": listing, "p_amount": amount, "p_request": request])
    }
}

enum LookMarketWords {
    static let problems: [String: String] = [
        "look_trade_unavailable": "Trading this for gold is not offered where you are.",
        "look_gone": "This look is no longer for sale. You were not charged.",
        "look_listed": "This look is already for sale.",
        "look_held": "Looks from a recent App Store purchase can be sold after a week.",
        "look_gold_new": "Gold bought in the last week cannot be spent on other players' looks yet.",
        "look_price": "That price is too far from what this look sells for.",
        "look_pair": "You have traded looks with this player often enough for now. Try again in a few weeks.",
        "look_account_new": "Looks can be traded once your account is a week old.",
        "look_admin": "Admin accounts have endless gold, so they cannot trade looks.",
        "price_changed": "The price has changed. Look at it again before you buy.",
        "auction_bound": "This look belongs to your account and cannot be sold.",
        "auction_limit": "You have as many looks for sale as one player can have.",
        "auction_level": "Trading looks opens together with auctions, at level 3.",
    ]

    static func title(_ look: String) -> String { SeasonRewards.item(look)?.title ?? "Look" }

    static func rarity(_ look: String) -> BoxRarity { GoldCosmetics.cosmetic(look)?.rarity ?? .common }

    static func origin(_ from: String) -> String {
        switch from {
        case "box": return "From a box."
        case "store": return "From the Store."
        case "market": return "Bought from a player."
        default: return "Given to you."
        }
    }

    static func ownedLine(_ own: LookOwned) -> String {
        let day: Date = Date(timeIntervalSince1970: own.since)
        return origin(own.from) + " Yours since " + day.formatted(.dateTime.day().month(.wide)) + "."
    }

    static func trend(_ percent: Int?) -> String? {
        guard let percent else { return nil }
        if percent == 0 { return "Same as last week" }
        return (percent < 0 ? "Down " : "Up ") + Figures.percentPoints(Double(abs(percent)), decimals: 0) + " this week"
    }

    static func source(_ read: LookPriceRead) -> String {
        let count: String = read.sales == 1 ? "1 sale" : "\(read.sales) sales"
        return "Middle price of \(count) of the \(title(read.look)) between players in the last \(read.days) days."
    }

    static func usual(_ read: LookPriceRead) -> String {
        "Too few players have sold this look for a market price. Looks this rare usually cost \(StoreText.gold(read.price))."
    }

    static let storefrontClosed = "Trading this for gold is not offered where you are."

    static func block(_ own: LookOwned) -> String? {
        if own.from == "box", own.state != "listed", !StoreGate.lookTradeAllowed { return storefrontClosed }
        switch own.state {
        case "held":
            guard let until = own.until else { return problems["look_held"] }
            return "Can be sold from " + Date(timeIntervalSince1970: until).formatted(.dateTime.day().month(.wide)) + ". It came with a recent App Store purchase."
        case "bound": return "Earned looks stay with you."
        case "listed": return "For sale now."
        default: return nil
        }
    }
}
