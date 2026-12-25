import Foundation

struct MarketSaleRow: Decodable, Equatable, Sendable {
    var address: String
    var size: Double
    var price: Double
    var daysAgo: Int
}

struct MarketStats: Decodable, Equatable, Sendable {
    var deals: Int
    var days: Int
    var price: Double?
    var low: Double?
    var high: Double?
    var bandLow: Double?
    var bandHigh: Double?
    var change: Double?
    var scope: String?
    var mille: Double?
    var base: Double?
    var value: Double?
    var kind: String?
    var city: String?
    var area: String?
    var country: String?
    var sizeFrom: Double?
    var asking: Double?
    var sales: [MarketSaleRow]?
}

enum PropertyMarketKind: String, Sendable {
    case plot, buildingForSale, buildingForRent
}

protocol AveragesOnlineService: Sendable {
    func placeMarket(placeID: String, rent: Bool) async throws -> MarketStats
    func companyPrice(trade: String, country: String) async throws -> MarketStats
    func propertyMarket(_ kind: PropertyMarketKind, country: String) async throws -> MarketStats
    func listingMarket(_ listingID: String) async throws -> MarketStats?
    func auctionMarket(_ defID: String) async throws -> MarketStats
    func homeAverage(design: String, country: String) async throws -> MarketStats
}

extension SupabaseOnlineService {
    func placeMarket(placeID: String, rent: Bool) async throws -> MarketStats {
        try decode(MarketStats.self, try await rpcData("place_market", ["p_place": placeID, "p_tenure": rent ? "lease" : "own"], read: true))
    }

    func companyPrice(trade: String, country: String) async throws -> MarketStats {
        try decode(MarketStats.self, try await rpcData("company_price", ["p_trade": trade, "p_country": country], read: true))
    }

    func propertyMarket(_ kind: PropertyMarketKind, country: String) async throws -> MarketStats {
        try decode(MarketStats.self, try await rpcData("property_market", ["p_kind": kind.rawValue, "p_country": country], read: true))
    }

    func listingMarket(_ listingID: String) async throws -> MarketStats? {
        try decode(MarketStats?.self, try await rpcData("listing_market", ["p_listing": listingID], read: true))
    }

    func auctionMarket(_ defID: String) async throws -> MarketStats {
        try decode(MarketStats.self, try await rpcData("auction_market", ["p_def": defID], read: true))
    }

    func homeAverage(design: String, country: String) async throws -> MarketStats {
        try decode(MarketStats.self, try await rpcData("home_average", ["p_design": design, "p_country": country], read: true))
    }
}

extension AveragesOnlineService {
    func placeMarket(placeID: String, rent: Bool) async throws -> MarketStats { throw OnlineError.offline }
    func companyPrice(trade: String, country: String) async throws -> MarketStats { throw OnlineError.offline }
    func propertyMarket(_ kind: PropertyMarketKind, country: String) async throws -> MarketStats { throw OnlineError.offline }
    func listingMarket(_ listingID: String) async throws -> MarketStats? { nil }
    func auctionMarket(_ defID: String) async throws -> MarketStats { throw OnlineError.offline }
    func homeAverage(design: String, country: String) async throws -> MarketStats { throw OnlineError.offline }
}
