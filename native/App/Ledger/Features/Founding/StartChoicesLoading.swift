import Foundation
import Simulation

private struct ServerTradeCount: Decodable {
    var trade: String
    var open: Int
    var held: Int
}

extension SupabaseOnlineService {
    fileprivate func startCitySupply(country: String, city: String) async throws -> [ServerTradeCount] {
        let data = try await rpcData("start_city_supply", ["p_country": country, "p_city": city], read: true)
        return try JSONDecoder().decode([ServerTradeCount].self, from: data)
    }

    fileprivate func holdStartChoices(country: String, city: String, trades: [String]) async throws {
        _ = try await rpcData("hold_start_choices", ["p_country": country, "p_city": city, "p_trades": trades])
    }
}

extension GameStore {
    func firstStartChoices() async -> [String] {
        let day = StartChoices.day(Date())
        guard let e = engine, e.isFirstFounding else { return [] }
        if let held = e.storedStartChoices(day: day) { return held }
        let country = e.homeCountry.code
        let city = e.homeCountry.cities.first { $0.id == e.openCityID }?.name ?? ""
        let server = OnlineBackend.shared as? SupabaseOnlineService
        var counts: [String: CityTradeCount]?
        if let server, let rows = try? await server.startCitySupply(country: country, city: city) {
            var found: [String: CityTradeCount] = [:]
            for row in rows {
                if let id = e.tradeID(named: row.trade) { found[id] = CityTradeCount(open: row.open, held: row.held) }
            }
            counts = found
        }
        let found = counts
        let chosen = await Task.detached(priority: .userInitiated) { e.startChoices(day: day, counts: found) }.value
        let kept = act { (e: inout GameEngine) in e.keepStartChoices(chosen, day: day) } ?? chosen
        if let server, !kept.isEmpty {
            try? await server.holdStartChoices(country: country, city: city, trades: kept.compactMap { e.data.catalog[$0]?.name })
        }
        return kept
    }
}
