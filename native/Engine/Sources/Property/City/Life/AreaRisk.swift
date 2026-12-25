public enum AreaMeasure: String, Codable, CaseIterable, Sendable {
    case alarm, locks, cameras, floodBarrier, filters, solarRoof
}

public struct AreaRiskReading: Equatable, Sendable {
    public var flood: Int
    public var breakIn: Int

    public init(flood: Int = 0, breakIn: Int = 0) {
        self.flood = flood
        self.breakIn = breakIn
    }
}

public enum AreaRisk {
    public static func reading(_ site: AreaSite, neighbours: [AreaNeighbour], measures: Set<AreaMeasure> = [], seed: Int, tuning: AreaTuning = .bundled) -> AreaRiskReading {
        let rules = tuning.risk
        var flood = 0
        if let water = site.waterDistance, water < rules.floodReach { flood = 100 - max(0, water) * 100 / max(1, rules.floodReach) }
        let base = rules.breakInByArea.indices.contains(site.area) ? rules.breakInByArea[site.area] : rules.typicalBreakIn
        let spread = AreaDraw.mille(seed: seed, key: site.blockKey, salt: 40) * (2 * rules.breakInSpread + 1) / 1000 - rules.breakInSpread
        let clubs = neighbours.contains { $0.category == "nightclub" && $0.distance <= tuning.walk } ? rules.breakInNightclub : 0
        var breakIn = min(100, max(0, base + spread + clubs))
        for measure in AreaMeasure.allCases where measures.contains(measure) {
            guard let effect = rules.measures[measure.rawValue] else { continue }
            breakIn = breakIn * (100 - effect.breakInPercent) / 100
            flood = flood * (100 - effect.floodPercent) / 100
        }
        return AreaRiskReading(flood: flood, breakIn: breakIn)
    }

    public static func measureCost(_ measure: AreaMeasure, buildingValue: Double, tuning: AreaTuning = .bundled) -> Double {
        (buildingValue * Double(tuning.risk.measures[measure.rawValue]?.costPermille ?? 0) / 1000).rounded()
    }

    public static func premiumPercent(_ reading: AreaRiskReading, tuning: AreaTuning = .bundled) -> Int {
        let rules = tuning.risk
        let extra = reading.flood * rules.premiumFloodPermille + (reading.breakIn - rules.typicalBreakIn) * rules.premiumBreakInPermille
        return min(rules.premiumHigh, max(rules.premiumLow, 100 + extra / 10))
    }

    public static func monthlyPremium(_ building: Building, value: Double, reading: AreaRiskReading, tuning: AreaTuning = .bundled, property: PropertyTuning = .bundled) -> Double {
        PropertyInsurance.monthlyPremium(building, value: value, tuning: property) * Double(premiumPercent(reading, tuning: tuning)) / 100
    }

    public static func stormSeverity(_ weather: Double, reading: AreaRiskReading, tuning: AreaTuning = .bundled) -> Double {
        weather * (1 + Double(reading.flood * tuning.risk.stormFloodPermille) / 1000)
    }

    public static func loanValuePercent(_ reading: AreaRiskReading, footfallPercent: Int = 100, homeValuePercent: Int = 100, tuning: AreaTuning = .bundled) -> Int {
        let rules = tuning.risk
        let lost = (reading.flood * rules.loanFloodPermille + max(0, reading.breakIn - rules.typicalBreakIn) * rules.loanBreakInPermille) / 10
        let busy = (footfallPercent - 100) * rules.loanBusyPermille / 10
        return min(rules.loanHigh, max(rules.loanLow, 100 - lost + busy + homeValuePercent - 100))
    }

    public static func loanValue(_ value: BuildingValue, percent: Int) -> Double {
        (value.total * Double(percent) / 100).rounded()
    }
}
