public struct AreaRiseInput: Equatable, Sendable {
    public var streetKey: Int
    public var pricePercentOfCity: Int
    public var cafeOwners: [String]
    public var parks: Int
    public var renovatedHomes: Int

    public init(streetKey: Int, pricePercentOfCity: Int, cafeOwners: [String], parks: Int, renovatedHomes: Int) {
        self.streetKey = streetKey
        self.pricePercentOfCity = pricePercentOfCity
        self.cafeOwners = cafeOwners
        self.parks = parks
        self.renovatedHomes = renovatedHomes
    }
}

public enum AreaRise {
    public static func takesOff(streetKey: Int, seed: Int, tuning: AreaTuning = .bundled) -> Bool {
        AreaDraw.mille(seed: seed, key: streetKey, salt: 50) < tuning.rise.takeOffSharePercent * 10
    }

    public static func target(_ input: AreaRiseInput, level: Int, seed: Int, tuning: AreaTuning = .bundled) -> Int {
        let rules = tuning.rise
        if level == 0 && input.pricePercentOfCity > rules.cheapBelowPercent { return 0 }
        let points = [min(rules.cafeMost, Set(input.cafeOwners).count) * rules.cafePoints,
                      min(rules.parkMost, max(0, input.parks)) * rules.parkPoints,
                      min(rules.renovatedMost, max(0, input.renovatedHomes)) * rules.renovatedPoints]
        guard points.filter({ $0 > 0 }).count >= rules.kindsNeeded else { return 0 }
        return min(takesOff(streetKey: input.streetKey, seed: seed, tuning: tuning) ? 100 : rules.stuckCeiling, points.reduce(0, +))
    }

    public static func weekly(level: Int, input: AreaRiseInput, seed: Int, tuning: AreaTuning = .bundled) -> Int {
        let goal = target(input, level: level, seed: seed, tuning: tuning)
        return goal > level ? min(goal, level + tuning.rise.riseWeekly) : max(goal, level - tuning.rise.fallWeekly)
    }

    public static func isUpAndComing(level: Int, tuning: AreaTuning = .bundled) -> Bool { level >= tuning.rise.knownAt }

    public static func footfallPercent(level: Int, tuning: AreaTuning = .bundled) -> Int { 100 + level * tuning.rise.footfallGainPercent / 100 }

    public static func valuePercent(level: Int, tuning: AreaTuning = .bundled) -> Int { 100 + level * tuning.rise.valueGainPercent / 100 }
}
