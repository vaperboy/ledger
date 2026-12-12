import Foundation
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
        return ServerGoodsListing(serverID: id, sellerName: sellerName, mine: mine, countryCode: countryCode, good: good, quantity: quantity, unitPrice: unitPrice, daysLeft: days)
    }
}

struct WalletWire: Decodable, Equatable, Sendable {
    var currency: String
    var balance: Double
    var depositRoom: Double
    var netWorth: Double
}

protocol PlayerMarketService: Sendable {
    func playerMarketBrowse(country: String?, kind: String?) async throws -> [ServerListingWire]
    func walletState() async throws -> WalletWire
}

extension PlayerMarketService {
    func playerMarketBrowse(country: String?, kind: String?) async throws -> [ServerListingWire] { throw OnlineError.offline }
    func walletState() async throws -> WalletWire { throw OnlineError.offline }
}

extension SupabaseOnlineService: PlayerMarketService {
    func playerMarketBrowse(country: String?, kind: String?) async throws -> [ServerListingWire] {
        var params: [String: Any] = ["p_limit": 300]
        if let country { params["p_country"] = country }
        if let kind { params["p_kind"] = kind }
        return try decode([ServerListingWire].self, try await rpcData("player_market_browse", params, read: true))
    }

    func walletState() async throws -> WalletWire {
        try decode(WalletWire.self, try await rpcData("wallet_state", [:], read: true))
    }
}
