import Foundation
import GameCore

public enum SpecialRules {
    public struct Lice: Equatable, Sendable {
        public var seasonTarget: [Double]
        public var densityPower: Double
        public var rise: Double
        public var fall: Double
        public var harmless: Double
        public var deathsPerPoint: Double
        public var slowPerPoint: Double
        public var maxSlow: Double
        public var treatAt: Double
        public var treatmentKeeps: Double
        public var treatmentWeeks: Int
        public var treatmentCostPerFish: Double

        public static let none = Lice(seasonTarget: [], densityPower: 0, rise: 0.2, fall: 0.2, harmless: 0, deathsPerPoint: 10,
                                      slowPerPoint: 0, maxSlow: 0, treatAt: 1, treatmentKeeps: 1, treatmentWeeks: 0, treatmentCostPerFish: 0)

        public func target(month: Int, density: Double) -> Double {
            seasonTarget.indices.contains(month) ? seasonTarget[month] * pow(density, densityPower) : 0
        }
    }

    public struct Values: Equatable, Sendable {
        public var lice = Lice.none
        public var stakePricePerBarrel = 190.0
        public var stakeShares: [Double] = [1]
        public var petroleumTax = false
        public var fixedTermWeeks = 52
    }

    public static let values: Values = {
        var v = Values()
        guard let url = Bundle.module.url(forResource: "special_rules", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let j = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return v }
        let l = j["salmonLice"]
        v.lice = Lice(seasonTarget: l["seasonTarget"].array.map { $0.double }, densityPower: l["densityPower"].double,
                      rise: l["rise"].double, fall: l["fall"].double, harmless: l["harmless"].double, deathsPerPoint: l["deathsPerPoint"].double,
                      slowPerPoint: l["slowPerPoint"].double, maxSlow: l["maxSlow"].double, treatAt: l["treatAt"].double,
                      treatmentKeeps: l["treatmentKeeps"].double, treatmentWeeks: l["treatmentWeeks"].int, treatmentCostPerFish: l["treatmentCostPerFish"].double)
        v.stakePricePerBarrel = j["oil"]["stakePricePerBarrel"].double
        v.stakeShares = j["oil"]["stakeShares"].array.map { $0.double }
        v.petroleumTax = j["oil"]["petroleumTax"].bool
        v.fixedTermWeeks = j["power"]["fixedTermWeeks"].int
        return v
    }()
}
