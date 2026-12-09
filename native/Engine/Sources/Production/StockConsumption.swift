import GameCore

public struct StockConsumption: Sendable, Equatable {
    public var lots: [StockLot]
    public var taken: [StockMovement]
    public var shortfall: Double

    public var totalCost: Double { taken.reduce(0) { $0 + $1.value } }
    public var takenQuantity: Double { taken.reduce(0) { $0 + $1.quantity } }

    public static func fifo(good: GoodID, quantity: Double, from lots: [StockLot]) -> StockConsumption {
        var remaining = quantity
        var taken: [StockMovement] = []
        var kept: [StockLot] = []
        let order = lots.enumerated().filter { $0.element.good == good }
            .sorted { ($0.element.receivedWeek, $0.element.id) < ($1.element.receivedWeek, $1.element.id) }
        var takeFromIndex: [Int: Double] = [:]
        for (index, lot) in order where remaining > 0 {
            let amount = min(lot.quantity, remaining)
            takeFromIndex[index] = amount
            taken.append(StockMovement(good: good, quantity: amount, unitCost: lot.unitCost))
            remaining -= amount
        }
        for (index, lot) in lots.enumerated() {
            var copy = lot
            copy.quantity -= takeFromIndex[index] ?? 0
            if copy.quantity > 0.000001 { kept.append(copy) }
        }
        return StockConsumption(lots: kept, taken: taken, shortfall: max(0, remaining))
    }
}
