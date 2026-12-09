import GameCore
import Production

public struct RecipeInput: Equatable, Sendable {
    public var good: GoodID
    public var quantity: Int

    public init(good: GoodID, quantity: Int) {
        self.good = good
        self.quantity = quantity
    }
}

public struct ProducerRecipe: Equatable, Sendable {
    public var output: GoodID
    public var outputPerBatch: Int
    public var inputs: [RecipeInput]
    public var machine: ProductionMachineKind
    public var overheadCostPerBatch: Double

    public init(output: GoodID, outputPerBatch: Int, inputs: [RecipeInput], machine: ProductionMachineKind, overheadCostPerBatch: Double) {
        self.output = output
        self.outputPerBatch = outputPerBatch
        self.inputs = inputs
        self.machine = machine
        self.overheadCostPerBatch = overheadCostPerBatch
    }
}
