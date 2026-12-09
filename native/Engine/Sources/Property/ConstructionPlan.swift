import Foundation
import GameCore

public enum ConstructionScope: Codable, Equatable, Sendable {
    case newBuilding(floors: Int)
    case addFloors(count: Int)
    case addRooms(count: Int)
    case raiseLuxury(floors: Int, from: Int)

    public var isNewBuilding: Bool {
        if case .newBuilding = self { return true }
        return false
    }
}

public struct ConstructionPlan: Codable, Equatable, Sendable {
    public var weeks: Int
    public var crewNeeded: Int
    public var materials: [GoodID: Int]
    public var materialCost: Double
    public var crewCost: Double
    public var permit: PermitRule?
    public var permitWeeks: Int

    public var buildCost: Double { materialCost + crewCost }
}

public enum ConstructionPlanner {
    public static func workFloors(scope: ConstructionScope, luxury: Int, tuning: PropertyTuning) -> Double {
        switch scope {
        case .newBuilding(let floors): return Double(floors)
        case .addFloors(let count): return Double(count)
        case .addRooms(let count): return Double(count) * tuning.upgrades.roomFloorEquivalent
        case .raiseLuxury(let floors, let from):
            return Double(floors) * tuning.upgrades.luxuryStepFloorShare * Double(max(luxury - from, 0))
        }
    }

    public static func permitRule(kind: BuildingKind, scope: ConstructionScope, tuning: PropertyTuning) -> PermitRule? {
        let rule = tuning.spec(for: kind).permit
        switch scope {
        case .newBuilding: return rule
        case .addFloors: return PermitRule(kind: .building, baseWeeks: max(rule.baseWeeks / 2, 1), fee: rule.fee * 0.4)
        case .addRooms, .raiseLuxury: return nil
        }
    }

    public static func permitWeeks(rule: PermitRule, country: String, tuning: PropertyTuning) -> Int {
        let multiplier = tuning.permits.countryMultiplier[country] ?? tuning.permits.defaultCountryMultiplier
        return max(1, Int((Double(rule.baseWeeks) * multiplier).rounded(.up)))
    }

    public static func plan(kind: BuildingKind, scope: ConstructionScope, luxury: Int, country: String, tuning: PropertyTuning = .bundled) -> ConstructionPlan {
        let spec = tuning.spec(for: kind)
        let work = workFloors(scope: scope, luxury: luxury, tuning: tuning)
        let costScale = tuning.luxuryStep(tuning.luxuryCostMultiplier, luxury: luxury)
        let weeksScale = tuning.luxuryStep(tuning.luxuryWeeksMultiplier, luxury: luxury)
        let fixed = scope.isNewBuilding ? spec.fixedWeeks : spec.fixedWeeks * 0.3
        let floor = scope.isNewBuilding ? 2 : tuning.upgrades.minimumWeeks
        let weeks = max(floor, Int(((fixed + spec.weeksPerFloor * work) * weeksScale).rounded(.up)))
        var materials: [GoodID: Int] = [:]
        var materialCost = 0.0
        for good in GoodID.buildingMaterials {
            let quantity = Int((spec.materialsPerFloor(of: good) * work * costScale).rounded(.up))
            guard quantity > 0 else { continue }
            materials[good] = quantity
            materialCost += Double(quantity) * tuning.materialPrice(good)
        }
        let rule = permitRule(kind: kind, scope: scope, tuning: tuning)
        return ConstructionPlan(
            weeks: weeks,
            crewNeeded: spec.crewSize,
            materials: materials,
            materialCost: materialCost,
            crewCost: Double(spec.crewSize * weeks) * tuning.crewWeeklyWage,
            permit: rule,
            permitWeeks: rule.map { permitWeeks(rule: $0, country: country, tuning: tuning) } ?? 0
        )
    }
}
