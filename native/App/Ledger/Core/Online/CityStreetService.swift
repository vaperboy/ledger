import Foundation
import Simulation

struct CityStreetRead: Decodable, Equatable, Sendable {
    struct Tally: Decodable, Equatable, Sendable {
        var street: String
        var votes: Int
    }

    struct Winner: Decodable, Equatable, Sendable {
        var street: String
        var votes: Int
        var month: String
    }

    var mine: String?
    var canVote: Bool
    var tally: [Tally]
    var winner: Winner?
    var podium: [Tally]?
}

protocol CityStreetService: Sendable {
    func cityStreet(country: String, city: String) async throws -> CityStreetRead
    func cityStreetVote(country: String, city: String, street: String) async throws -> CityStreetRead
}

extension SupabaseOnlineService: CityStreetService {
    func cityStreet(country: String, city: String) async throws -> CityStreetRead {
        try decode(CityStreetRead.self, try await rpcData("city_street", ["p_country": country, "p_city": city], read: true))
    }

    func cityStreetVote(country: String, city: String, street: String) async throws -> CityStreetRead {
        try decode(CityStreetRead.self, try await rpcData("city_street_vote", ["p_country": country, "p_city": city, "p_street": street]))
    }
}

extension GameStore {
    @discardableResult
    func loadCityStreet(_ key: CityKey, voting street: String? = nil) async -> CityStreetRead? {
        guard let service = OnlineBackend.shared as? any CityStreetService else { return nil }
        let answer: CityStreetRead?
        if let street {
            answer = try? await service.cityStreetVote(country: key.countryCode, city: key.cityID, street: street)
        } else {
            answer = try? await service.cityStreet(country: key.countryCode, city: key.cityID)
        }
        if let answer { act { (e: inout GameEngine) in e.setAreaPlaque(city: key.text, street: answer.winner?.street) } }
        return answer
    }
}
