import GameCore

public struct SpoilageWriteOff: Codable, Sendable, Equatable {
    public var good: GoodID
    public var quantity: Double
    public var value: Double
}

public struct WarehouseSpoilageResult: Sendable, Equatable {
    public var warehouse: Warehouse
    public var writeOffs: [SpoilageWriteOff]
}

extension Warehouse {
    public static let coldShelfLifeFactor = 4

    public func spoiling(week: Int, catalogue: ProductionCatalogue) -> WarehouseSpoilageResult {
        var kept: [StockLot] = []
        var losses: [GoodID: SpoilageWriteOff] = [:]
        var order: [GoodID] = []
        for lot in lots {
            guard let good = catalogue.good(lot.good), let shelfLife = good.shelfLifeWeeks else {
                kept.append(lot)
                continue
            }
            let age = week - lot.receivedWeek
            let expiryWeeks = isCold ? shelfLife * Self.coldShelfLifeFactor : shelfLife
            let gradual = isCold ? 0 : min(1, max(0, good.weeklySpoilage ?? 0))
            let lostShare = age >= expiryWeeks ? 1 : gradual
            let lost = lot.quantity * lostShare
            guard lost > 0 else {
                kept.append(lot)
                continue
            }
            if losses[lot.good] == nil { order.append(lot.good) }
            var entry = losses[lot.good] ?? SpoilageWriteOff(good: lot.good, quantity: 0, value: 0)
            entry.quantity += lost
            entry.value += lost * lot.unitCost
            losses[lot.good] = entry
            var rest = lot
            rest.quantity -= lost
            if rest.quantity > 0.000001 { kept.append(rest) }
        }
        var next = self
        next.lots = kept
        return WarehouseSpoilageResult(warehouse: next, writeOffs: order.compactMap { losses[$0] })
    }
}
