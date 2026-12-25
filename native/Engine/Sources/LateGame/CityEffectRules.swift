import Foundation

public struct CityEffectInputs: Equatable, Sendable {
    public var stadiumUpkeepPaid: Bool?
    public var bridgeUpkeepPaid: Bool?
    public var airportUpkeepPaid: Bool?
    public var eventToday: Bool

    public init(stadiumUpkeepPaid: Bool? = nil, bridgeUpkeepPaid: Bool? = nil, airportUpkeepPaid: Bool? = nil, eventToday: Bool = false) {
        self.stadiumUpkeepPaid = stadiumUpkeepPaid
        self.bridgeUpkeepPaid = bridgeUpkeepPaid
        self.airportUpkeepPaid = airportUpkeepPaid
        self.eventToday = eventToday
    }
}

public enum CityEffectRules {
    public static func footfallFactor(_ inputs: CityEffectInputs, tuning: LateTuning = .bundled) -> Double {
        var factor = 1.0
        if let paid = inputs.airportUpkeepPaid { factor *= 1 + LandmarkRules.effect(.airport, upkeepPaid: paid, tuning: tuning) }
        if inputs.eventToday, let paid = inputs.stadiumUpkeepPaid { factor *= 1 + LandmarkRules.effect(.stadium, upkeepPaid: paid, tuning: tuning) }
        if inputs.eventToday { factor *= 1 + tuning.events.eventDayFootfall }
        return factor
    }

    public static func deliveryTimeFactor(_ inputs: CityEffectInputs, tuning: LateTuning = .bundled) -> Double {
        guard let paid = inputs.bridgeUpkeepPaid else { return 1 }
        return 1 - LandmarkRules.effect(.bridge, upkeepPaid: paid, tuning: tuning)
    }
}
