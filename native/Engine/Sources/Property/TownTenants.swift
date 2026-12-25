import Foundation

public enum TownTenants {
    public static func units(_ building: Building, tuning: PropertyTuning = .bundled) -> Int {
        building.capacity(tuning: tuning)
    }

    public static func fairRentPerUnit(_ building: Building, districtIndex: Double, cityRentLevel: Double = 1, tuning: PropertyTuning = .bundled) -> Double {
        let spec = tuning.spec(for: building.kind)
        let luxury = tuning.luxuryStep(tuning.luxuryRentMultiplier, luxury: building.luxury)
        return spec.fairRentPerUnitMonthly * luxury * pow(districtIndex, tuning.valuation.districtExponent) * cityRentLevel
    }

    public static func targetOccupancy(_ building: Building, rentPerUnit: Double, districtIndex: Double, cityRentLevel: Double = 1, tuning: PropertyTuning = .bundled) -> Double {
        let rules = tuning.tenants
        let fair = fairRentPerUnit(building, districtIndex: districtIndex, cityRentLevel: cityRentLevel, tuning: tuning)
        guard fair > 0 else { return 0 }
        let conditionAppeal = BuildingCondition.rentFactor(building.condition, tuning: tuning) / (tuning.condition.rentBase + tuning.condition.rentSpan)
        let appeal = conditionAppeal * tuning.luxuryStep(rules.luxuryAppeal, luxury: building.luxury) * pow(districtIndex, rules.districtAppealExponent)
        let ratio = max(rentPerUnit, fair * rules.minimumRentShare) / (fair * appeal)
        return rules.maxOccupancy / (1 + exp(rules.steepness * (log(ratio) - rules.shift)))
    }

    public static func weekly(_ building: Building, districtIndex: Double, cityRentLevel: Double = 1, tuning: PropertyTuning = .bundled) -> Building {
        guard case .rentedToTown(var tenancy) = building.use else { return building }
        let target = targetOccupancy(building, rentPerUnit: tenancy.rentPerUnitMonthly, districtIndex: districtIndex, cityRentLevel: cityRentLevel, tuning: tuning)
        tenancy.occupancy += (target - tenancy.occupancy) * tuning.tenants.weeklyAdjust
        var next = building
        next.use = .rentedToTown(tenancy)
        if let kind = lodgerKind(tenancy) { next.condition = max(0, next.condition - kind.wearPerWeek) }
        return next
    }

    public static func lodgerKind(_ tenancy: TownTenancy) -> PeopleTuning.TenantKind? {
        tenancy.lodger.flatMap { PeopleTuning.bundled.tenantKind($0.kind) }
    }

    public static func startRenting(_ building: Building, rentPerUnit: Double? = nil, districtIndex: Double, cityRentLevel: Double = 1, tuning: PropertyTuning = .bundled) -> Building? {
        let rent = rentPerUnit ?? fairRentPerUnit(building, districtIndex: districtIndex, cityRentLevel: cityRentLevel, tuning: tuning)
        var next = building
        guard next.setUse(.rentedToTown(TownTenancy(rentPerUnitMonthly: rent)), tuning: tuning) else { return nil }
        return next
    }

    public static func monthlyRent(_ building: Building, tuning: PropertyTuning = .bundled) -> [PropertyEffect] {
        guard case .rentedToTown(let tenancy) = building.use else { return [] }
        let share = Double(lodgerKind(tenancy)?.rentPercent ?? 100) / 100
        let income = tenancy.rentPerUnitMonthly * Double(units(building, tuning: tuning)) * tenancy.occupancy * share
        return income > 0 ? [.receive(income, .rentIncome)] : []
    }
}
