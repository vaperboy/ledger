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
    public var heightCost: Double? = nil

    public var buildCost: Double { materialCost + crewCost + (heightCost ?? 0) }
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
        return max(1, Int(saturating: (Double(rule.baseWeeks) * multiplier).rounded(.up)))
    }

    public static func plan(kind: BuildingKind, scope: ConstructionScope, luxury: Int, country: String, existingFloors: Int = 0, share: Double = 1, tuning: PropertyTuning = .bundled) -> ConstructionPlan {
        let spec = tuning.spec(for: kind)
        let work = workFloors(scope: scope, luxury: luxury, tuning: tuning)
        let costScale = tuning.luxuryStep(tuning.luxuryCostMultiplier, luxury: luxury)
        let weeksScale = tuning.luxuryStep(tuning.luxuryWeeksMultiplier, luxury: luxury)
        let fixed = scope.isNewBuilding ? spec.fixedWeeks : spec.fixedWeeks * 0.3
        let floor = scope.isNewBuilding ? 2 : tuning.upgrades.minimumWeeks
        let weeks = max(floor, Int(saturating: ((fixed + spec.weeksPerFloor * work) * weeksScale).rounded(.up)))
        var materials: [GoodID: Int] = [:]
        var materialCost = 0.0
        for good in GoodID.buildingMaterials {
            let quantity = Int(saturating: (spec.materialsPerFloor(of: good) * work * costScale * share).rounded(.up))
            guard quantity > 0 else { continue }
            materials[good] = quantity
            materialCost += Double(quantity) * tuning.materialPrice(good)
        }
        let rule = permitRule(kind: kind, scope: scope, tuning: tuning)
        let height = heightCost(spec: spec, scope: scope, existingFloors: existingFloors, scale: costScale * share, tuning: tuning)
        return ConstructionPlan(
            weeks: weeks,
            crewNeeded: spec.crewSize,
            materials: materials,
            materialCost: materialCost,
            crewCost: Double(spec.crewSize * weeks) * tuning.crewWeeklyWage * share,
            permit: rule,
            permitWeeks: rule.map { permitWeeks(rule: $0, country: country, tuning: tuning) } ?? 0,
            heightCost: height > 0 ? height : nil
        )
    }

    public static func heightCost(spec: BuildingSpec, scope: ConstructionScope, existingFloors: Int, scale: Double, tuning: PropertyTuning) -> Double {
        let added: ClosedRange<Int>
        switch scope {
        case .newBuilding(let floors) where floors > 0: added = 1...floors
        case .addFloors(let count) where count > 0: added = (existingFloors + 1)...(existingFloors + count)
        default: return 0
        }
        let perFloor = GoodID.buildingMaterials.reduce(0.0) { $0 + spec.materialsPerFloor(of: $1) * tuning.materialPrice($1) } * scale
        let steps = added.reduce(0) { $0 + max(0, $1 - tuning.height.freeFloors) }
        return (perFloor * tuning.height.sharePerFloor * Double(steps)).rounded()
    }
}
