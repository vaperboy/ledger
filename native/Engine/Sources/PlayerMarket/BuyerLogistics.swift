public struct BuyerLogistics: Equatable, Codable, Sendable {
    public var ownsTrucksInDestination: Bool
    public var ownsWarehouseInDestination: Bool

    public init(ownsTrucksInDestination: Bool = false, ownsWarehouseInDestination: Bool = false) {
        self.ownsTrucksInDestination = ownsTrucksInDestination
        self.ownsWarehouseInDestination = ownsWarehouseInDestination
    }

    public var qualifies: Bool { ownsTrucksInDestination || ownsWarehouseInDestination }
}
