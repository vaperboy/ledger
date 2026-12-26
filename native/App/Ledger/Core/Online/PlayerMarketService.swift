import Foundation
import GameCore
import Businesses
import Simulation

struct ServerListingWire: Decodable, Equatable, Sendable {
    var id: String
    var sellerID: String
    var sellerName: String
    var mine: Bool
    var computer: Bool
    var kind: String
    var countryCode: String
    var good: String?
    var quantity: Int
    var unitPrice: Double
    var expiresAt: Double

    func goodsListing(now: Date) -> ServerGoodsListing? {
        guard kind == "goods", let good, quantity > 0, unitPrice > 0 else { return nil }
        let days: Int = max(1, Int(((expiresAt - now.timeIntervalSince1970) / 86_400).rounded(.up)))
        return ServerGoodsListing(serverID: id, sellerName: sellerName, mine: mine, countryCode: countryCode, good: good, quantity: quantity, unitPrice: unitPrice, daysLeft: days, computer: computer)
    }
}

struct ServerMineWire: Decodable, Sendable {
    struct Row: Decodable, Sendable {
        var id: String
        var kind: String
        var countryCode: String
        var good: String?
        var quantity: Int

        var ownGoods: ServerOwnGoods? {
            guard kind == "goods", let good else { return nil }
            return ServerOwnGoods(serverID: id, good: good, countryCode: countryCode, quantity: quantity)
        }
    }

    var listings: [Row]
}

protocol PlayerMarketService: Sendable {
    func playerMarketMine() async throws -> ServerMineWire
    func playerMarketBrowse(country: String?, kind: String?) async throws -> [ServerListingWire]
    func goodsMarket(country: String) async throws -> GoodsMarketBoard
    func worldEconomy() async throws -> WorldEconomyBoard
    func exportQuotes(from country: String) async throws -> JSONValue
    func importQuotes(to country: String) async throws -> JSONValue
    func sellExports(request: String, lines: [[String: Any]]) async throws -> JSONValue
    func reportGoodsWeek(_ report: GoodsWeekReport) async throws
    func marketPrices(country: String, keys: [String]) async throws -> ItemMarketBoard
}

extension PlayerMarketService {
    func playerMarketMine() async throws -> ServerMineWire { throw OnlineError.offline }
    func playerMarketBrowse(country: String?, kind: String?) async throws -> [ServerListingWire] { throw OnlineError.offline }
    func goodsMarket(country: String) async throws -> GoodsMarketBoard { throw OnlineError.offline }
    func worldEconomy() async throws -> WorldEconomyBoard { throw OnlineError.offline }
    func exportQuotes(from country: String) async throws -> JSONValue { throw OnlineError.offline }
    func importQuotes(to country: String) async throws -> JSONValue { throw OnlineError.offline }
    func sellExports(request: String, lines: [[String: Any]]) async throws -> JSONValue { throw OnlineError.offline }
    func reportGoodsWeek(_ report: GoodsWeekReport) async throws { throw OnlineError.offline }
    func marketPrices(country: String, keys: [String]) async throws -> ItemMarketBoard { throw OnlineError.offline }
}

extension SupabaseOnlineService: PlayerMarketService {
    func playerMarketMine() async throws -> ServerMineWire {
        try decode(ServerMineWire.self, try await rpcData("player_market_mine", [:], read: true))
    }

    func playerMarketBrowse(country: String?, kind: String?) async throws -> [ServerListingWire] {
        var params: [String: Any] = ["p_limit": 300]
        if let country { params["p_country"] = country }
        if let kind { params["p_kind"] = kind }
        return try decode([ServerListingWire].self, try await rpcData("player_market_browse", params, read: true))
    }

    func goodsMarket(country: String) async throws -> GoodsMarketBoard {
        try decode(GoodsMarketBoard.self, try await rpcData("goods_market", ["p_country": country], read: true))
    }

    func worldEconomy() async throws -> WorldEconomyBoard {
        try decode(WorldEconomyBoard.self, try await rpcData("world_economy", [:], read: true))
    }

    func exportQuotes(from country: String) async throws -> JSONValue {
        try decode(JSONValue.self, try await rpcData("export_quotes", ["p_from": country], read: true))
    }

    func importQuotes(to country: String) async throws -> JSONValue {
        try decode(JSONValue.self, try await rpcData("import_quotes", ["p_to": country], read: true))
    }

    func sellExports(request: String, lines: [[String: Any]]) async throws -> JSONValue {
        try decode(JSONValue.self, try await rpcData("sell_exports", ["p_request": request, "p_lines": lines]))
    }

    func marketPrices(country: String, keys: [String]) async throws -> ItemMarketBoard {
        try decode(ItemMarketBoard.self, try await rpcData("market_prices", ["p_country": country, "p_keys": keys], read: true))
    }

    func reportGoodsWeek(_ report: GoodsWeekReport) async throws {
        let goods: [String: [String: Double]] = report.goods.mapValues { ["bought": $0.bought, "wanted": $0.wanted, "produced": $0.produced, "imported": $0.imported] }
        _ = try await rpcData("report_goods_week", ["p_week": report.week, "p_goods": goods, "p_country": report.countryCode])
    }

}
