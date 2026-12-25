import GameCore

public struct AreaAir: Equatable, Sendable {
    public var noise: Int
    public var smoke: Int
    public var green: Int

    public init(noise: Int = 0, smoke: Int = 0, green: Int = 0) {
        self.noise = noise
        self.smoke = smoke
        self.green = green
    }
}

public enum AreaEnvironment {
    public static let homeCategories: Set<String> = ["house", "flats"]

    public static func air(_ neighbours: [AreaNeighbour], tuning: AreaTuning = .bundled) -> AreaAir {
        let rules = tuning.environment
        var noise = 0, smoke = 0, green = 0, clean = 0
        for neighbour in neighbours where neighbour.distance <= rules.reach {
            let near = AreaDraw.falloff(neighbour.distance, reach: rules.reach, nextDoor: tuning.nextDoor)
            let filter = neighbour.filtered ? 100 - rules.filterPercent : 100
            let solar = neighbour.solar ? 100 - rules.solarPercent : 100
            noise += (rules.noise[neighbour.category] ?? 0) * near * filter / 100_000
            smoke += (rules.smoke[neighbour.category] ?? 0) * near * filter / 100_000 * solar / 100
            let park = (rules.park[neighbour.category] ?? 0) * near / 1000
            green += park
            clean += park / 2
        }
        return AreaAir(noise: min(rules.maxLevel, max(0, noise - clean)), smoke: min(rules.maxLevel, max(0, smoke - clean)), green: min(rules.maxLevel, green))
    }

    public static func homeValuePercent(_ air: AreaAir, tuning: AreaTuning = .bundled) -> Int {
        let rules = tuning.environment
        let drop = min(rules.maxDropPercent, (air.noise * rules.noiseValuePermille + air.smoke * rules.smokeValuePermille) / 1000)
        let gain = min(rules.maxGainPercent, air.green * rules.parkValuePermille / 1000)
        return 100 - drop + gain
    }

    public static func valuePercent(_ category: String, air: AreaAir, tuning: AreaTuning = .bundled) -> Int {
        homeCategories.contains(category) ? homeValuePercent(air, tuning: tuning) : 100
    }

    public static func powerPercent(solar: Bool, filtered: Bool, park: Bool, tuning: AreaTuning = .bundled) -> Int {
        let rules = tuning.environment
        return (solar ? 100 - rules.solarPowerSavedPercent : 100) * (filtered ? 100 - rules.filterPowerSavedPercent : 100) / 100
            * (park ? 100 - rules.parkPowerSavedPercent : 100) / 100
    }

    public static func needsPower(_ category: String, tuning: AreaTuning = .bundled) -> Bool { (tuning.environment.power[category] ?? 0) > 0 }

    public static func weeklyPower(_ category: String, m2: Int, solar: Bool, tuning: AreaTuning = .bundled) -> [GoodID: Double] {
        let each = tuning.environment.power[category] ?? 0
        guard each > 0, m2 > 0 else { return [:] }
        let share = solar ? 100 - tuning.environment.solarPowerSavedPercent : 100
        return [GoodID(rawValue: "power"): Double(each * m2 * share) / 10_000]
    }
}
