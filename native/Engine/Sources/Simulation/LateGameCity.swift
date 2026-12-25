import Foundation
import GameCore
import LateGame

public extension GameEngine {
    mutating func rememberCityEffects(_ key: String, _ inputs: CityEffectInputs) {
        update { s, _, _ in
            var value = s.rest[GameState.lateKey] ?? .object([:])
            var towns = value["fx"].object
            var town: [String: JSONValue] = [:]
            if let paid = inputs.stadiumUpkeepPaid { town["stadium"] = .bool(paid) }
            if let paid = inputs.bridgeUpkeepPaid { town["bridge"] = .bool(paid) }
            if let paid = inputs.airportUpkeepPaid { town["airport"] = .bool(paid) }
            if inputs.eventToday { town["event"] = .number(Double(s.lateDay)) }
            towns[key] = town.isEmpty ? nil : .object(town)
            value["fx"] = .object(towns)
            s.rest[GameState.lateKey] = value
        }
    }

    func cityEffects(_ key: String) -> CityEffectInputs {
        let town = state.rest[GameState.lateKey]?["fx"][key] ?? .null
        func paid(_ kind: String) -> Bool? { town[kind].isNull ? nil : town[kind].bool }
        return CityEffectInputs(stadiumUpkeepPaid: paid("stadium"), bridgeUpkeepPaid: paid("bridge"), airportUpkeepPaid: paid("airport"),
                                eventToday: !town["event"].isNull && town["event"].int == state.lateDay)
    }

    func cityEventFootfall(_ key: String) -> Double {
        CityEffectRules.footfallFactor(cityEffects(key))
    }
}
