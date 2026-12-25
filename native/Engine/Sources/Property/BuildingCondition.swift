public enum BuildingCondition {
    public static func fullUpkeepWeekly(kind: BuildingKind, floors: Int, luxury: Int, share: Double = 1, tuning: PropertyTuning = .bundled) -> Double {
        tuning.spec(for: kind).upkeepPerFloorWeekly * Double(floors) * tuning.luxuryStep(tuning.luxuryCostMultiplier, luxury: luxury) * share
    }

    public static func weekly(_ building: Building, upkeepSpend: Double, tuning: PropertyTuning = .bundled) -> (Building, [PropertyEffect]) {
        let full = fullUpkeepWeekly(kind: building.kind, floors: building.floors, luxury: building.luxury, share: building.plot.share(building.kind, tuning: tuning), tuning: tuning)
        let spend = max(upkeepSpend, 0)
        let share = full > 0 ? min(spend / full, 1) : 0
        let change = share * tuning.condition.restorePerFullUpkeep - tuning.condition.weeklyDecay
        var next = building
        next.condition = min(max(building.condition + change, 0), 100)
        var effects: [PropertyEffect] = []
        if spend > 0 { effects.append(.pay(spend, .upkeep)) }
        if next.condition < tuning.district.runDownBelow, building.condition >= tuning.district.runDownBelow {
            effects.append(.notice(PropertyNotice(kind: .conditionLow, subjectID: building.id)))
        }
        return (next, effects)
    }

    public static func rentFactor(_ condition: Double, tuning: PropertyTuning = .bundled) -> Double {
        tuning.condition.rentBase + tuning.condition.rentSpan * clamped(condition)
    }

    public static func valueFactor(_ condition: Double, tuning: PropertyTuning = .bundled) -> Double {
        tuning.condition.valueBase + tuning.condition.valueSpan * clamped(condition)
    }

    private static func clamped(_ condition: Double) -> Double { min(max(condition, 0), 100) / 100 }
}
