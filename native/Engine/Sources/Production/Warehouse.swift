import GameCore

public struct Warehouse: Codable, Sendable, Equatable {
    public var owner: OwnerRef
    public var building: AssetRef
    public var capacity: Double
    public var lots: [StockLot]
    public var nextLotID: Int
    public var isCold: Bool

    public init(owner: OwnerRef, building: AssetRef, capacity: Double, lots: [StockLot] = [], nextLotID: Int = 1, isCold: Bool = false) {
        self.isCold = isCold
        self.owner = owner
        self.building = building
        self.capacity = capacity
        self.lots = lots
        self.nextLotID = nextLotID
    }

    public func usedSpace(_ catalogue: ProductionCatalogue) -> Double {
        lots.reduce(0) { $0 + $1.quantity * (catalogue.good($1.good)?.volume ?? 1) }
    }

    public func freeSpace(_ catalogue: ProductionCatalogue) -> Double { max(0, capacity - usedSpace(catalogue)) }

    public func quantity(of good: GoodID) -> Double {
        lots.filter { $0.good == good }.reduce(0) { $0 + $1.quantity }
    }

    public func value(of good: GoodID) -> Double {
        lots.filter { $0.good == good }.reduce(0) { $0 + $1.value }
    }

    public func adding(_ movement: StockMovement, week: Int, catalogue: ProductionCatalogue) -> (warehouse: Warehouse, stored: Double, rejected: Double) {
        let volume = catalogue.good(movement.good)?.volume ?? 1
        let fits = volume > 0 ? freeSpace(catalogue) / volume : movement.quantity
        let stored = max(0, min(movement.quantity, fits))
        guard stored > 0 else { return (self, 0, movement.quantity) }
        var next = self
        next.lots.append(StockLot(id: nextLotID, good: movement.good, quantity: stored, unitCost: movement.unitCost, owner: owner, receivedWeek: week))
        next.nextLotID += 1
        return (next, stored, movement.quantity - stored)
    }
}
