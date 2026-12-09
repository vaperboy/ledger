public struct District: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var country: String
    public var city: String
    public var name: String
    public var valueIndex: Double
    public var baseline: Double

    public init(id: String, country: String, city: String, name: String, valueIndex: Double = 1, baseline: Double = 1) {
        self.id = id
        self.country = country
        self.city = city
        self.name = name
        self.valueIndex = valueIndex
        self.baseline = baseline
    }
}

public struct NeighbourhoodPulse: Equatable, Sendable {
    public var completedGoodBuildings: Int
    public var emptyBuildings: Int
    public var runDownBuildings: Int

    public init(completedGoodBuildings: Int = 0, emptyBuildings: Int = 0, runDownBuildings: Int = 0) {
        self.completedGoodBuildings = completedGoodBuildings
        self.emptyBuildings = emptyBuildings
        self.runDownBuildings = runDownBuildings
    }

    public static func measure(buildings: [Building], completedIDs: Set<Int>, tuning: PropertyTuning = .bundled) -> NeighbourhoodPulse {
        let good = buildings.filter { completedIDs.contains($0.id) && $0.condition >= tuning.district.goodBuildingMinCondition }.count
        let empty = buildings.filter { $0.use == .empty }.count
        let runDown = buildings.filter { $0.condition < tuning.district.runDownBelow }.count
        return NeighbourhoodPulse(completedGoodBuildings: good, emptyBuildings: empty, runDownBuildings: runDown)
    }
}

public enum DistrictValue {
    public static func weekly(_ district: District, housingFactor: Double, pulse: NeighbourhoodPulse, tuning: PropertyTuning = .bundled) -> District {
        let rules = tuning.district
        let target = district.baseline * housingFactor
        let pull = (target - district.valueIndex) * rules.pullToEconomy
        let boost = Double(pulse.completedGoodBuildings) * rules.goodBuildingBoost
        let drag = Double(pulse.emptyBuildings) * rules.emptyBuildingDrag + Double(pulse.runDownBuildings) * rules.runDownDrag
        let limit = district.valueIndex * rules.maxWeeklyMove
        let move = min(max(pull + boost - drag, -limit), limit)
        var next = district
        next.valueIndex = min(max(district.valueIndex + move, rules.minIndex), rules.maxIndex)
        return next
    }

    public static func weekly(districts: [District], housingFactor: Double, buildings: [Building], completedIDs: Set<Int>, tuning: PropertyTuning = .bundled) -> [District] {
        districts.map { district in
            let nearby = buildings.filter { $0.plot.country == district.country && $0.plot.city == district.city && $0.plot.district == district.name }
            let pulse = NeighbourhoodPulse.measure(buildings: nearby, completedIDs: completedIDs, tuning: tuning)
            return weekly(district, housingFactor: housingFactor, pulse: pulse, tuning: tuning)
        }
    }
}
