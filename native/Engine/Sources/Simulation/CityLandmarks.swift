import Foundation
import GameCore
import LateGame
import Property

public struct CityLandmarkOpen: Equatable, Sendable {
    public var kind: String
    public var upkeepPaid: Bool

    public init(kind: String, upkeepPaid: Bool) {
        self.kind = kind
        self.upkeepPaid = upkeepPaid
    }
}

public extension GameState {
    static let stadiumEventDays = 3

    func cityLandmarkLift(_ cityKey: String, today: Int = TrustedClock.utcDay()) -> Double {
        let value = rest[Self.lateKey]?["lift"][cityKey] ?? .null
        var lift = value.isNull ? 1 : value.double
        let stadium = rest[Self.lateKey]?["stadium"][cityKey] ?? .null
        if stadium["days"].array.contains(where: { abs($0.int - today) <= Self.stadiumEventDays }) { lift += stadium["lift"].double }
        return min(1.25, max(1, lift))
    }

    func cityBridgePaid(_ cityKey: String) -> Bool? {
        let value = rest[Self.lateKey]?["bridge"][cityKey] ?? .null
        return value.isNull ? cityEffects(cityKey).bridgeUpkeepPaid : value.bool
    }

    func cityBridgeInputs(_ cityKey: String) -> CityEffectInputs {
        CityEffectInputs(bridgeUpkeepPaid: cityBridgePaid(cityKey))
    }

    func cityBridgeLift(_ cityKey: String, placeID: String, map: CityNeighbourhood, tuning: LateTuning = .bundled) -> Double {
        guard let paid = cityBridgePaid(cityKey), map.plan.nearRiverCrossing(placeID, reach: tuning.landmarks.bridgeReach) else { return 1 }
        let full = tuning.landmarks.bridgeCustomers
        return 1 + (paid ? full : full * tuning.landmarks.unpaidEffect)
    }

    func cityTripMinutes(_ cityKey: String, from: String, to: String, minutes: Int, map: CityNeighbourhood) -> Int {
        guard map.plan.across(from, to) else { return minutes }
        return max(1, Int((Double(minutes) * CityEffectRules.deliveryTimeFactor(cityBridgeInputs(cityKey))).rounded()))
    }

    mutating func markCityEventDay(_ keys: [String]? = nil, today: Int = TrustedClock.utcDay()) {
        guard var value = rest[Self.lateKey] else { return }
        let held = value["events"].object
        var towns = value["fx"].object
        for key in keys ?? held.keys.sorted() {
            var town = towns[key]?.object ?? [:]
            town["event"] = (held[key] ?? .null).array.contains { $0.int == today } ? .number(Double(lateDay)) : nil
            towns[key] = town.isEmpty ? nil : .object(town)
        }
        guard value["fx"].object != towns else { return }
        value["fx"] = .object(towns)
        rest[Self.lateKey] = value
    }
}

public extension GameEngine {
    mutating func noteCityLandmarks(_ cityKey: String, open: [CityLandmarkOpen], eventThisWeek: Bool, events: [Int] = [], today: Int = TrustedClock.utcDay()) {
        var lift = 1.0
        var stadium = 0.0
        for one in open {
            guard let kind = LandmarkKindID(rawValue: one.kind) else { continue }
            if kind == .airport { lift += LandmarkRules.effect(kind, upkeepPaid: one.upkeepPaid) }
            if kind == .stadium { stadium += LandmarkRules.effect(kind, upkeepPaid: one.upkeepPaid) }
        }
        let bridge = open.first { $0.kind == LandmarkKindID.bridge.rawValue }.map { $0.upkeepPaid }
        let days = events.isEmpty && eventThisWeek ? [today] : events
        let entries: [(key: String, value: JSONValue?)] = [
            ("bridge", bridge.map { .bool($0) }),
            ("lift", lift == 1 ? nil : .number(lift)),
            ("stadium", stadium == 0 || days.isEmpty ? nil : .object(["lift": .number(stadium), "days": .array(days.sorted().map { .number(Double($0)) })])),
            ("events", events.isEmpty ? nil : .array(events.sorted().map { .number(Double($0)) })),
        ]
        let changed = entries.contains { (state.rest[GameState.lateKey]?[$0.key][cityKey] ?? .null) != ($0.value ?? .null) }
        let dated = !events.isEmpty || !(state.rest[GameState.lateKey]?["events"][cityKey] ?? .null).isNull
        guard changed || dated else { return }
        update { s, _, _ in
            var value = s.rest[GameState.lateKey] ?? .object([:])
            for entry in entries {
                var towns = value[entry.key].object
                towns[cityKey] = entry.value
                value[entry.key] = .object(towns)
            }
            s.rest[GameState.lateKey] = value
            if dated { s.markCityEventDay([cityKey], today: today) }
        }
    }
}
