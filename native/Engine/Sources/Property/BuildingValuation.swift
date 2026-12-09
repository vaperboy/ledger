import Foundation

public struct BuildingValue: Equatable, Sendable {
    public var building: Double
    public var land: Double
    public var total: Double { building + land }
}

public enum BuildingValuation {
    public static func value(_ building: Building, districtIndex: Double, tuning: PropertyTuning = .bundled) -> BuildingValue {
        let premium = 1 + tuning.luxuryStep(tuning.luxuryValuePremium, luxury: building.luxury)
        let district = pow(districtIndex, tuning.valuation.districtExponent)
        let structure = building.buildCost * BuildingCondition.valueFactor(building.condition, tuning: tuning) * premium * district
        return BuildingValue(building: structure, land: building.plot.currentValue(districtIndex: districtIndex))
    }

    public static func repairCost(_ building: Building, damageShare: Double) -> Double {
        building.buildCost * damageShare
    }
}
