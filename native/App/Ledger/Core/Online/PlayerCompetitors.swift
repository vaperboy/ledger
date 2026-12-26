import Foundation
import GameCore
import Businesses

struct PlayerCompetitor: Codable, Hashable, Identifiable, Sendable {
    struct Owner: Codable, Hashable, Sendable {
        var id: String
        var code: String
        var displayName: String
        var avatarColour: Int
        var avatarLook: String? = nil
    }

    var id: String
    var name: String
    var trade: String
    var city: String
    var countryCode: String
    var health: BusinessHealth
    var sameCity: Bool
    var priceLevel: Int
    var staff: Int
    var owner: Owner?
    var companyKey: String?
    var placeID: String? = nil
}

struct CityCompany: Decodable, Sendable {
    var id: String
    var name: String
    var owner: String
    var trade: String
    var city: String
    var countryCode: String
    var size: Double
    var priceLevel: Int? = nil
    var rank: Int? = nil
    var placeID: String? = nil

    var rival: RealCompany {
        RealCompany(name: name, owner: owner, trade: trade, city: city, countryCode: countryCode, size: size, id: id,
                    priceLevel: priceLevel ?? 0, rank: rank ?? 0, placeID: placeID ?? "")
    }
}

extension SupabaseOnlineService {
    func cityCompanies(countryCode: String) async throws -> [CityCompany] {
        try decode([CityCompany].self, try await rpcData("city_companies", ["p_country": countryCode]))
    }

    func marketCompetitors(trade: String, city: String, countryCode: String) async throws -> [PlayerCompetitor] {
        try decode([PlayerCompetitor].self, try await rpcData("market_competitors", ["p_trade": trade, "p_city": city, "p_country": countryCode]))
    }
}

enum CompetitorCache {
    private static func key(_ trade: String, _ city: String, _ country: String) -> String {
        "ledger.competitors." + [trade, city, country].map { $0.lowercased() }.joined(separator: "|")
    }

    static func load(trade: String, city: String, countryCode: String) -> [PlayerCompetitor]? {
        guard let data = UserDefaults.standard.data(forKey: key(trade, city, countryCode)) else { return nil }
        return try? JSONDecoder().decode([PlayerCompetitor].self, from: data)
    }

    static func save(_ list: [PlayerCompetitor], trade: String, city: String, countryCode: String) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        UserDefaults.standard.set(data, forKey: key(trade, city, countryCode))
    }
}
