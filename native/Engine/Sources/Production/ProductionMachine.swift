public struct ProductionMachine: Codable, Sendable, Equatable {
    public static let minimumWorkingCondition = 0.1

    public var id: Int
    public var kind: ProductionMachineKind
    public var condition: Double

    public init(id: Int, kind: ProductionMachineKind, condition: Double = 1) {
        self.id = id
        self.kind = kind
        self.condition = condition
    }

    public var isWorking: Bool { condition >= Self.minimumWorkingCondition }
}
