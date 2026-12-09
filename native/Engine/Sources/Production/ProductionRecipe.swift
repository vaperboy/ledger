import GameCore

public struct GoodQuantity: Codable, Sendable, Equatable {
    public var good: GoodID
    public var quantity: Double

    public init(good: GoodID, quantity: Double) {
        self.good = good
        self.quantity = quantity
    }
}

public struct ProductionRecipe: Codable, Sendable, Equatable {
    public var id: String
    public var chain: String
    public var step: Int
    public var inputs: [GoodQuantity]
    public var outputs: [GoodQuantity]
    public var machine: ProductionMachineKind
    public var workers: Int
    public var hoursPerBatch: Double
    public var seasonalYield: [Double]?

    public var isExtraction: Bool { inputs.isEmpty }

    public func yieldFactor(in season: ProductionSeason) -> Double {
        guard let table = seasonalYield, table.count == ProductionSeason.allCases.count else { return 1 }
        return table[season.index]
    }
}
