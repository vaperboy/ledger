import GameCore

public struct WageOwed: Codable, Sendable, Equatable {
    public var workerID: Int
    public var hours: Double
    public var amount: Double
}

public enum ProductionLimit: String, Codable, Sendable {
    case noRecipe, noMachines, noWorkers, noInputs, noStorage, machines, workers, inputs, storage, demand
}

public enum ProductionNotice: Codable, Sendable, Equatable {
    case noRecipeChosen
    case noWorkingMachine(ProductionMachineKind)
    case notEnoughWorkers(needed: Int, assigned: Int)
    case inputShortage(GoodID)
    case storageFull(GoodID)
    case machineWornOut(machineID: Int)
    case outOfSeason(ProductionSeason)
}

public struct ProductionEffects: Codable, Sendable, Equatable {
    public var consumed: [StockMovement] = []
    public var produced: [StockMovement] = []
    public var wagesOwed: [WageOwed] = []
    public var wearCost: Double = 0
    public var notices: [ProductionNotice] = []

    public var totalWages: Double { wagesOwed.reduce(0) { $0 + $1.amount } }
    public var inputCost: Double { consumed.reduce(0) { $0 + $1.value } }
    public var producedValue: Double { produced.reduce(0) { $0 + $1.value } }
}
