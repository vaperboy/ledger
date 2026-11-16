import Foundation

/// One company on the player exchange as the server sends it. Prices are in the company's own currency; the server decides price, hours and matching.
struct LiveListing: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var companyKey: String
    var ownerID: String
    var ownerName: String
    var mine: Bool
    var country: String
    var currency: String
    var totalShares: Int
    var marketCap: Double
    var price: Double
    var prevClose: Double
    var change: Double
    var dayHigh: Double
    var dayLow: Double
    var volume: Int
    var bestBid: Double?
    var bestAsk: Double?
    var navPerShare: Double
    var limitLow: Double
    var limitHigh: Double
    var isOpen: Bool
    var opensAt: Date?
    var closesAt: Date?
    var tz: String
    var myShares: Int
    var lastTradeAt: Date?
}

struct LiveHolding: Decodable, Equatable, Identifiable, Sendable {
    var listingID: String
    var name: String
    var currency: String
    var shares: Int
    var cost: Double
    var price: Double
    var value: Double
    var id: String { listingID }
}

struct LiveOrder: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var listingID: String
    var name: String
    var side: String
    var shares: Int
    var remaining: Int
    var price: Double
    var queued: Bool
    var createdAt: Date
}

struct LiveMe: Decodable, Equatable, Sendable {
    var holdings: [LiveHolding]
    var orders: [LiveOrder]
}

struct LiveBook: Decodable, Equatable, Sendable {
    struct Level: Decodable, Equatable, Sendable { var price: Double; var shares: Int }
    struct Trade: Decodable, Equatable, Sendable { var price: Double; var shares: Int; var at: Date }
    var bids: [Level]
    var asks: [Level]
    var trades: [Trade]
}

struct LiveOrderResult: Decodable, Equatable, Sendable {
    var orderID: String
    var filled: Int
    var remaining: Int
    var queued: Bool
    var opensAt: Date?
}

/// The player exchange. Offline there is no server market, so nothing is listed that the player does not own.
protocol ExchangeLiveService: Sendable {
    var isLive: Bool { get }
    func board() async throws -> [LiveListing]
    func book(_ listingID: String) async throws -> LiveBook
    func me() async throws -> LiveMe
    /// A nil price is a market order. `cash` is what the player holds in the company's currency; the server checks a buy against it.
    func place(listingID: String, buy: Bool, shares: Int, price: Double?, currency: String, cash: Double) async throws -> LiveOrderResult
    func cancel(orderID: String) async throws
    func list(companyKey: String, name: String, value: Double, currency: String) async throws
    func delist(listingID: String) async throws
    func reportValue(listingID: String, value: Double) async throws
}

struct OfflineExchangeService: ExchangeLiveService {
    var isLive: Bool { false }
    func board() async throws -> [LiveListing] { throw OnlineError.offline }
    func book(_ listingID: String) async throws -> LiveBook { throw OnlineError.offline }
    func me() async throws -> LiveMe { throw OnlineError.offline }
    func place(listingID: String, buy: Bool, shares: Int, price: Double?, currency: String, cash: Double) async throws -> LiveOrderResult { throw OnlineError.offline }
    func cancel(orderID: String) async throws { throw OnlineError.offline }
    func list(companyKey: String, name: String, value: Double, currency: String) async throws { throw OnlineError.offline }
    func delist(listingID: String) async throws { throw OnlineError.offline }
    func reportValue(listingID: String, value: Double) async throws { throw OnlineError.offline }
}

extension SupabaseOnlineService: ExchangeLiveService {
    nonisolated var isLive: Bool { true }

    func board() async throws -> [LiveListing] { try decode([LiveListing].self, try await rpcData("exchange_board")) }

    func book(_ listingID: String) async throws -> LiveBook { try decode(LiveBook.self, try await rpcData("exchange_book", ["p_listing": listingID])) }

    func me() async throws -> LiveMe { try decode(LiveMe.self, try await rpcData("exchange_me")) }

    func place(listingID: String, buy: Bool, shares: Int, price: Double?, currency: String, cash: Double) async throws -> LiveOrderResult {
        var params: [String: Any] = ["p_listing": listingID, "p_side": buy ? "buy" : "sell", "p_shares": shares, "p_currency": currency, "p_cash": cash]
        if let price { params["p_price"] = price } else { params["p_price"] = NSNull() }
        return try decode(LiveOrderResult.self, try await rpcData("place_live_order", params))
    }

    func cancel(orderID: String) async throws { _ = try await rpcData("cancel_exchange_order", ["p_order": orderID]) }

    func list(companyKey: String, name: String, value: Double, currency: String) async throws {
        _ = try await rpcData("list_on_exchange", ["p_company_key": companyKey, "p_name": String(name.prefix(40)), "p_value": value, "p_currency": currency])
    }

    func delist(listingID: String) async throws { _ = try await rpcData("delist_from_exchange", ["p_listing": listingID]) }

    func reportValue(listingID: String, value: Double) async throws { _ = try await rpcData("report_exchange_value", ["p_listing": listingID, "p_value": value]) }
}

extension OnlineBackend {
    static var exchangeLive: any ExchangeLiveService { (shared as? SupabaseOnlineService) ?? OfflineExchangeService() }
}

/// Words for the refusals of the exchange and the election calls.
enum ExchangeWireText {
    static func message(_ key: String) -> String? {
        switch key {
        case "market_closed": return "The market is closed. Leave a limit order and it is matched when it opens."
        case "exchange_cash": return "You do not have enough cash for that, counting your other open buy orders."
        case "too_small": return "The company is too small to list."
        case "already_listed": return "This company is already listed."
        case "too_many": return "You do not have that many shares free to sell."
        case "too_many_orders": return "You have as many open orders as you can. Cancel one first."
        case "currency_mismatch": return "That order is in the wrong currency."
        case "invalid_order": return "That order is not allowed."
        case "new_account": return "Trading opens four weeks after you start."
        case "outside_band": return "That price is too far from the company's book value."
        case "outside_holders": return "You cannot delist while others hold shares."
        case "barred": return "You are banned from trading."
        case "promise_invalid", "promise_no_change", "too_many_promises": return "A promise must change a tax rate, one of each kind, at most three."
        default: return nil
        }
    }
}
