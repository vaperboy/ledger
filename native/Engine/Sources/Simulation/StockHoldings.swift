import Foundation
import GameCore
import Property
import Production

enum StockDetail {
    static let good = "sg"
    static let quantity = "quantity"
    static let unitCost = "unitCost"
    static let week = "sw"
    static let warehouse = "sh"
    static let value = BuildingDetail.value
}

extension GameState {
    static let storageKinds: Set<BuildingKind> = [.factory, .warehouse, .farm]
    static let storageVolumePerSquareMetre = 2.0

    func stockLot(_ record: HoldingRecord) -> (lot: StockLot, warehouse: Int)? {
        let d = record.detail
        guard record.ref.kind == .stockLot, let quantity = d[StockDetail.quantity]?.double, let warehouse = d[StockDetail.warehouse]?.int else { return nil }
        let lot = StockLot(id: record.ref.id, good: GoodID(rawValue: d[StockDetail.good]?.string ?? ""), quantity: quantity, unitCost: d[StockDetail.unitCost]?.double ?? 0,
                           owner: record.owner, receivedWeek: d[StockDetail.week]?.int ?? 0)
        return (lot, warehouse)
    }

    func stockLots(in building: AssetRef) -> [StockLot] {
        holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0) }.filter { $0.warehouse == building.id }.map(\.lot).sorted { $0.id < $1.id }
    }

    public func stock(of good: GoodID, in building: AssetRef) -> Double {
        stockLots(in: building).filter { $0.good == good }.reduce(0) { $0 + $1.quantity }
    }

    public func stockHeld(of good: GoodID) -> Double {
        holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0) }.filter { $0.lot.good == good }.reduce(0) { $0 + $1.lot.quantity }
    }

    public func stockValue() -> Double {
        holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0) }.reduce(0) { $0 + $1.lot.value }
    }

    func storageBuilding(_ ref: AssetRef) -> Building? {
        guard let b = building(ref), Self.storageKinds.contains(b.kind) else { return nil }
        return b
    }

    func warehouse(of building: Building, tuning: PropertyTuning) -> Warehouse {
        let capacity = Double(building.capacity(tuning: tuning)) * Self.storageVolumePerSquareMetre
        return Warehouse(owner: playerOwner, building: building.assetRef, capacity: capacity, lots: stockLots(in: building.assetRef), nextLotID: nextID + 1, isCold: isCold(building.assetRef))
    }

    static let yardID = 0

    func yardWarehouse() -> Warehouse {
        let ref = AssetRef(kind: .building, id: Self.yardID)
        return Warehouse(owner: playerOwner, building: ref, capacity: .infinity, lots: stockLots(in: ref), nextLotID: nextID + 1)
    }

    mutating func moveLotsToYard(from building: AssetRef) {
        for r in holdings.held(by: playerOwner, kind: .stockLot) where stockLot(r)?.warehouse == building.id {
            setBuildingDetail(r.ref, StockDetail.warehouse, .number(Double(Self.yardID)))
        }
    }

    mutating func store(_ warehouse: Warehouse) {
        for r in holdings.held(by: playerOwner, kind: .stockLot) where stockLot(r)?.warehouse == warehouse.building.id { _ = try? holdings.remove(r.ref) }
        for lot in warehouse.lots {
            let detail: [String: JSONValue] = [StockDetail.good: .string(lot.good.rawValue), StockDetail.quantity: .number(lot.quantity), StockDetail.unitCost: .number(lot.unitCost),
                                               StockDetail.week: .number(Double(lot.receivedWeek)), StockDetail.warehouse: .number(Double(warehouse.building.id)), StockDetail.value: .number(lot.value)]
            try? holdings.add(HoldingRecord(ref: lot.assetRef, owner: playerOwner, detail: detail))
        }
        nextID = max(nextID, warehouse.nextLotID - 1, (warehouse.lots.map(\.id).max() ?? 0))
    }

    mutating func consumeStock(good: GoodID, quantity: Double) -> (taken: [StockMovement], shortfall: Double) {
        var remaining = quantity
        var taken: [StockMovement] = []
        let lots = holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0)?.lot }.filter { $0.good == good }
            .sorted { ($0.receivedWeek, $0.id) < ($1.receivedWeek, $1.id) }
        for lot in lots where remaining > 0.000001 {
            let amount = min(lot.quantity, remaining)
            remaining -= amount
            taken.append(StockMovement(good: good, quantity: amount, unitCost: lot.unitCost))
            if lot.quantity - amount > 0.000001 {
                setBuildingDetail(lot.assetRef, StockDetail.quantity, .number(lot.quantity - amount))
                setBuildingDetail(lot.assetRef, StockDetail.value, .number((lot.quantity - amount) * lot.unitCost))
            } else {
                _ = try? holdings.remove(lot.assetRef)
            }
        }
        return (taken, max(0, remaining))
    }
}
