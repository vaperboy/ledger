import Foundation

/// Another player's company in the same trade and country, as the market lists it.
struct PlayerCompetitor: Codable, Hashable, Identifiable, Sendable {
    struct Owner: Codable, Hashable, Sendable {
        var id: String
        var code: String
        var displayName: String
        var avatarColour: Int
        /// The owner's shared look text (avatar, backdrop); older cached lists and servers leave it out.
        var avatarLook: String? = nil
    }

    var id: String
    var name: String
    var trade: String
    var city: String
    var countryCode: String
    var health: OnlineCompanyHealth
    var sameCity: Bool
    var priceLevel: Int
    var staff: Int
    var owner: Owner?
}

extension SupabaseOnlineService {
    func marketCompetitors(trade: String, city: String, countryCode: String) async throws -> [PlayerCompetitor] {
        try decode([PlayerCompetitor].self, try await rpcData("market_competitors", ["p_trade": trade, "p_city": city, "p_country": countryCode]))
    }
}

/// The last list seen for each market, so the Market app still shows competitors offline.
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
