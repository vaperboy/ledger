import Foundation
import GameCore
import LateGame

public struct CityLandmarkOpen: Equatable, Sendable {
    public var kind: String
    public var upkeepPaid: Bool

    public init(kind: String, upkeepPaid: Bool) {
        self.kind = kind
        self.upkeepPaid = upkeepPaid
    }
}

public extension GameState {
    func cityLandmarkLift(_ cityKey: String) -> Double {
        let value = rest[Self.lateKey]?["lift"][cityKey] ?? .null
        return value.isNull ? 1 : min(1.25, max(1, value.double))
    }
}

public extension GameEngine {
    mutating func noteCityLandmarks(_ cityKey: String, open: [CityLandmarkOpen], eventThisWeek: Bool) {
        var lift = 1.0
        for one in open {
            guard let kind = LandmarkKindID(rawValue: one.kind), kind == .airport || (kind == .stadium && eventThisWeek) else { continue }
            lift += LandmarkRules.effect(kind, upkeepPaid: one.upkeepPaid)
        }
        guard abs(state.cityLandmarkLift(cityKey) - lift) > 0.0001 else { return }
        update { s, _, _ in
            var value = s.rest[GameState.lateKey] ?? .object([:])
            var lifts = value["lift"].object
            lifts[cityKey] = lift == 1 ? nil : .number(lift)
            value["lift"] = .object(lifts)
            s.rest[GameState.lateKey] = value
        }
    }
}
