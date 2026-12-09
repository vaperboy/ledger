public struct ProductionMachineSpec: Codable, Sendable, Equatable {
    public var kind: ProductionMachineKind
    public var purchasePrice: Double
    public var lifeBatches: Double

    public var wearCostPerBatch: Double { purchasePrice / lifeBatches }
    public var conditionLossPerBatch: Double { 1 / lifeBatches }
}
