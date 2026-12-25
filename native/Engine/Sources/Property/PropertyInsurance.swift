import GameCore

public enum DamageKind: String, Codable, Sendable { case fire, storm }

public struct PropertyDamage: Equatable, Sendable {
    public var kind: DamageKind
    public var share: Double
}

public enum PropertyRandom {
    public static func make(seed: Int, buildingID: Int, week: Int) -> DeterministicRandom {
        var random = DeterministicRandom(seed: seed &* 1_000_003 &+ buildingID &* 7_919 &+ week &* 104_729)
        _ = random.next()
        return random
    }
}

public enum PropertyInsurance {
    public static func monthlyPremium(_ building: Building, value: Double, area: Double = 1, tuning: PropertyTuning = .bundled) -> Double {
        building.insured ? value * tuning.insurance.monthlyPremiumShare * area : 0
    }

    public static func monthly(_ building: Building, value: Double, area: Double = 1, tuning: PropertyTuning = .bundled) -> [PropertyEffect] {
        let premium = monthlyPremium(building, value: value, area: area, tuning: tuning)
        return premium > 0 ? [.pay(premium, .insurancePremium)] : []
    }

    public static func weeklyRoll(_ building: Building, week: Int, seed: Int, stormSeverity: Double = 1, tuning: PropertyTuning = .bundled) -> PropertyDamage? {
        let rules = tuning.insurance
        var random = PropertyRandom.make(seed: seed, buildingID: building.id, week: week)
        let risk = 1 + (100 - building.condition) / 100 * rules.conditionRiskSpan
        if random.chance(rules.fireChanceWeekly * risk) {
            return PropertyDamage(kind: .fire, share: random.range(rules.fireDamageMin, rules.fireDamageMax))
        }
        if random.chance(rules.stormChanceWeekly * risk * max(stormSeverity, 0)) {
            return PropertyDamage(kind: .storm, share: random.range(rules.stormDamageMin, rules.stormDamageMax))
        }
        return nil
    }

    public static func deductible(value: Double, repair: Double, tuning: PropertyTuning = .bundled) -> Double {
        min(max(value * tuning.insurance.deductibleShareOfValue, tuning.insurance.deductibleMinimum), repair)
    }

    public static func apply(_ damage: PropertyDamage, to building: Building, value: Double? = nil, tuning: PropertyTuning = .bundled) -> (Building, [PropertyEffect]) {
        let repair = BuildingValuation.repairCost(building, damageShare: damage.share)
        var next = building
        next.condition = max(building.condition - damage.share * tuning.insurance.conditionLossPerDamageShare, 0)
        let kind: PropertyNoticeKind = damage.kind == .fire ? .fire : .storm
        var effects: [PropertyEffect] = [.notice(PropertyNotice(kind: kind, subjectID: building.id)), .pay(repair, .repair)]
        if building.insured {
            let worth = value ?? building.buildCost
            effects.append(.receive(repair - deductible(value: worth, repair: repair, tuning: tuning), .insuranceClaim))
            effects.append(.notice(PropertyNotice(kind: .claimPaid, subjectID: building.id)))
        }
        return (next, effects)
    }

    public static func weekly(_ building: Building, week: Int, seed: Int, stormSeverity: Double = 1, value: Double? = nil, tuning: PropertyTuning = .bundled) -> (Building, [PropertyEffect]) {
        guard let damage = weeklyRoll(building, week: week, seed: seed, stormSeverity: stormSeverity, tuning: tuning) else { return (building, []) }
        return apply(damage, to: building, value: value, tuning: tuning)
    }
}
