import Foundation
import GameCore
import Production

public struct PropertyTuning: Codable, Equatable, Sendable {
    public struct PlotRules: Codable, Equatable, Sendable {
        public var basePricePerM2: Double
        public var cityPriceFloor: Double
        public var yearlyRentShare: [String: Double]
    }

    public struct ProjectManagerRules: Codable, Equatable, Sendable {
        public var feeShare: Double
    }

    public struct PermitRules: Codable, Equatable, Sendable {
        public var defaultCountryMultiplier: Double
        public var countryMultiplier: [String: Double]
    }

    public struct HeightRules: Codable, Equatable, Sendable {
        public var freeFloors: Int
        public var sharePerFloor: Double
    }

    public struct UpgradeRules: Codable, Equatable, Sendable {
        public var roomFloorEquivalent: Double
        public var luxuryStepFloorShare: Double
        public var minimumWeeks: Int
    }

    public struct DistrictRules: Codable, Equatable, Sendable {
        public var minIndex: Double
        public var maxIndex: Double
        public var pullToEconomy: Double
        public var goodBuildingBoost: Double
        public var goodBuildingMinCondition: Double
        public var emptyBuildingDrag: Double
        public var runDownDrag: Double
        public var runDownBelow: Double
        public var maxWeeklyMove: Double
    }

    public struct ConditionRules: Codable, Equatable, Sendable {
        public var weeklyDecay: Double
        public var restorePerFullUpkeep: Double
        public var newBuildingCondition: Double
        public var rentBase: Double
        public var rentSpan: Double
        public var guestBase: Double
        public var guestSpan: Double
        public var valueBase: Double
        public var valueSpan: Double
    }

    public struct ValuationRules: Codable, Equatable, Sendable {
        public var districtExponent: Double
    }

    public struct InsuranceRules: Codable, Equatable, Sendable {
        public var monthlyPremiumShare: Double
        public var fireChanceWeekly: Double
        public var stormChanceWeekly: Double
        public var conditionRiskSpan: Double
        public var fireDamageMin: Double
        public var fireDamageMax: Double
        public var stormDamageMin: Double
        public var stormDamageMax: Double
        public var conditionLossPerDamageShare: Double
        public var deductibleShareOfValue: Double
        public var deductibleMinimum: Double
    }

    public struct TenantRules: Codable, Equatable, Sendable {
        public var maxOccupancy: Double
        public var steepness: Double
        public var shift: Double
        public var weeklyAdjust: Double
        public var districtAppealExponent: Double
        public var luxuryAppeal: [Double]
        public var minimumRentShare: Double
    }

    public struct RentLevelRules: Codable, Equatable, Sendable {
        public var base: Double
        public var slope: Double
    }

    public struct StageRules: Codable, Equatable, Sendable {
        public var groundWorksEnd: Double
        public var frameEnd: Double
        public var windowsAndRoofEnd: Double
        public var insideWorkEnd: Double
    }

    public var materialPrices: [String: Double] = [:]
    public var crewWeeklyWage: Double
    public var floorHeightM: Double
    public var townRentLevel: RentLevelRules
    public var stages: StageRules
    public var luxuryCostMultiplier: [Double]
    public var luxuryWeeksMultiplier: [Double]
    public var luxuryRentMultiplier: [Double]
    public var luxuryValuePremium: [Double]
    public var plot: PlotRules
    public var projectManager: ProjectManagerRules
    public var permits: PermitRules
    public var height: HeightRules
    public var upgrades: UpgradeRules
    public var district: DistrictRules
    public var condition: ConditionRules
    public var valuation: ValuationRules
    public var insurance: InsuranceRules
    public var tenants: TenantRules
    public var kinds: [String: BuildingSpec]

    private enum CodingKeys: String, CodingKey {
        case crewWeeklyWage, floorHeightM, townRentLevel, stages, luxuryCostMultiplier, luxuryWeeksMultiplier, luxuryRentMultiplier, luxuryValuePremium
        case plot, projectManager, permits, height, upgrades, district, condition, valuation, insurance, tenants, kinds
    }

    public func spec(for kind: BuildingKind) -> BuildingSpec { kinds[kind.rawValue]! }

    public func townRentLevel(cityRent: Double) -> Double { townRentLevel.base + townRentLevel.slope * cityRent }

    public func materialPrice(_ good: GoodID) -> Double { materialPrices[good.rawValue] ?? 0 }

    public func luxuryStep(_ values: [Double], luxury: Int) -> Double {
        values[min(max(luxury, 1), values.count) - 1]
    }

    public static let bundled: PropertyTuning = {
        guard let url = Bundle.module.url(forResource: "buildings", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url),
              var tuning = try? JSONDecoder().decode(PropertyTuning.self, from: data),
              let catalogue = try? ProductionCatalogue.bundled() else {
            fatalError("buildings.json or production.json missing or invalid")
        }
        tuning.materialPrices = Dictionary(uniqueKeysWithValues: catalogue.constructionGoods.map { ($0.id.rawValue, $0.basePrice) })
        return tuning
    }()
}
