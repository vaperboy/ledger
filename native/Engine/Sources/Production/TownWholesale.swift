import GameCore

public struct TownSale: Sendable, Equatable {
    public var warehouse: Warehouse
    public var sold: [StockMovement]
    public var revenue: Double
    public var costOfGoods: Double
    public var shortfall: Double

    public var profit: Double { revenue - costOfGoods }
}

public enum TownWholesale {
    public static let priceShare = 0.4

    public static func unitPrice(of good: GoodID, catalogue: ProductionCatalogue) -> Double? {
        catalogue.good(good).map { $0.basePrice * priceShare }
    }

    public static func buyLeftovers(good: GoodID, quantity: Double, from warehouse: Warehouse, catalogue: ProductionCatalogue) -> TownSale {
        guard let price = unitPrice(of: good, catalogue: catalogue) else {
            return TownSale(warehouse: warehouse, sold: [], revenue: 0, costOfGoods: 0, shortfall: quantity)
        }
        let taken = StockConsumption.fifo(good: good, quantity: quantity, from: warehouse.lots)
        var next = warehouse
        next.lots = taken.lots
        return TownSale(warehouse: next, sold: taken.taken, revenue: taken.takenQuantity * price, costOfGoods: taken.totalCost, shortfall: taken.shortfall)
    }

    public static func buyAllLeftovers(good: GoodID, from warehouse: Warehouse, catalogue: ProductionCatalogue) -> TownSale {
        buyLeftovers(good: good, quantity: warehouse.quantity(of: good), from: warehouse, catalogue: catalogue)
    }
}
