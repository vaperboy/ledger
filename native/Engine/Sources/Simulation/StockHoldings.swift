import Foundation
import GameCore
import Businesses
import Property
import Production

extension GameState {
    static let storageKinds: Set<BuildingKind> = [.factory, .warehouse, .farm]
    static let storageVolumePerSquareMetre = 2.0

    func stockLot(_ record: HoldingRecord) -> (lot: StockLot, warehouse: Int)? {
        let d = record.detail
        guard record.ref.kind == .stockLot, let quantity = d[MarketStockDetail.quantity]?.double else { return nil }
        let lot = StockLot(id: record.ref.id, good: GoodID(rawValue: d[MarketStockDetail.good]?.string ?? ""), quantity: quantity, unitCost: d[MarketStockDetail.unitCost]?.double ?? 0,
                           owner: record.owner, receivedWeek: d[MarketStockDetail.week]?.int ?? 0, countryCode: d[MarketStockDetail.country]?.string ?? homeCountryCode,
                           businessID: d[MarketStockDetail.business]?.int, makerID: d[MarketStockDetail.maker]?.int)
        return (lot, d[MarketStockDetail.warehouse]?.int ?? Self.yardID)
    }

    func stockLots(in building: AssetRef) -> [StockLot] {
        holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0) }.filter { $0.warehouse == building.id }.map(\.lot).sorted { $0.id < $1.id }
    }

    public func stock(of good: GoodID, in building: AssetRef) -> Double {
        stockLots(in: building).filter { $0.good == good }.reduce(0) { $0 + $1.quantity }
    }

    func playerLots(of good: GoodID, countryCode: String? = nil, business: Int? = nil) -> [(lot: StockLot, warehouse: Int)] {
        holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0) }
            .filter { $0.lot.good == good && (countryCode == nil || $0.lot.countryCode == countryCode) && isFreeStock($0.lot.businessID, for: business) }
            .sorted { ($0.lot.receivedWeek, $0.lot.id) < ($1.lot.receivedWeek, $1.lot.id) }
    }

    func unitsOnOrder(of good: GoodID, countryCode: String) -> Int {
        let held = playerLots(of: good, countryCode: countryCode).reduce(0) { $0 + $1.lot.quantity }
        let coming = marketWorld.deliveries.filter { $0.buyer == playerOwner && $0.good == good && $0.toCountryCode == countryCode && $0.forBusiness == nil }
        return Int(saturating: held.rounded(.down)) + coming.reduce(0) { $0 + $1.quantity }
    }

    func isFreeStock(_ reservedFor: Int?, for business: Int? = nil) -> Bool {
        guard let reservedFor else { return true }
        return reservedFor == business || company(reservedFor)?.status.isLive != true
    }

    public func stockHeld(of good: GoodID) -> Double {
        playerLots(of: good).reduce(0) { $0 + $1.lot.quantity }
    }

    public func stockValue() -> Double {
        holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0) }.reduce(0) { $0 + $1.lot.value }
    }

    func storageBuilding(_ ref: AssetRef) -> Building? {
        guard let b = building(ref), Self.storageKinds.contains(b.kind) else { return nil }
        return b
    }

    func floorArea(of building: Building, tuning: PropertyTuning) -> (total: Double, rentedOut: Double) {
        let total = Double(building.capacity(tuning: tuning))
        let rented = cityPlaceID(of: building.assetRef).map { DeliveryRules.rentedOutM2(self, placeID: $0) } ?? 0
        return (total, min(total, rented))
    }

    func warehouse(of building: Building, tuning: PropertyTuning) -> Warehouse {
        let area = floorArea(of: building, tuning: tuning)
        let capacity = (area.total - area.rentedOut) * Self.storageVolumePerSquareMetre
        return Warehouse(owner: playerOwner, building: building.assetRef, capacity: capacity, lots: stockLots(in: building.assetRef), nextLotID: nextID + 1, isCold: isCold(building.assetRef))
    }

    func warehouse(at ref: AssetRef, tuning: PropertyTuning) -> Warehouse? {
        if let building = storageBuilding(ref) { return warehouse(of: building, tuning: tuning) }
        guard let site = productionSite(ref) else { return nil }
        return Warehouse(owner: playerOwner, building: ref, capacity: site.squareMetres * Self.storageVolumePerSquareMetre, lots: stockLots(in: ref), nextLotID: nextID + 1, isCold: isCold(ref))
    }

    func storageCountry(_ ref: AssetRef) -> String? {
        storageBuilding(ref)?.plot.country ?? productionSite(ref)?.countryCode
    }

    static let yardID = 0

    func yardWarehouse() -> Warehouse {
        let ref = AssetRef(kind: .building, id: Self.yardID)
        return Warehouse(owner: playerOwner, building: ref, capacity: .infinity, lots: stockLots(in: ref), nextLotID: nextID + 1)
    }

    mutating func moveStrandedStockToYard() {
        var kept: [Int: Bool] = [:]
        for r in holdings.held(by: playerOwner, kind: .stockLot) {
            guard let place = stockLot(r)?.warehouse, place != Self.yardID else { continue }
            let stands = kept[place] ?? {
                let record = holdings.record(AssetRef(kind: .building, id: place))
                return record?.owner == playerOwner || record?.usedBy != nil
            }()
            kept[place] = stands
            if !stands { setBuildingDetail(r.ref, MarketStockDetail.warehouse, .number(Double(Self.yardID))) }
        }
    }

    mutating func moveLotsToYard(from building: AssetRef) {
        for r in holdings.held(by: playerOwner, kind: .stockLot) where stockLot(r)?.warehouse == building.id {
            setBuildingDetail(r.ref, MarketStockDetail.warehouse, .number(Double(Self.yardID)))
        }
    }

    mutating func store(_ warehouse: Warehouse) {
        for r in holdings.held(by: playerOwner, kind: .stockLot) where stockLot(r)?.warehouse == warehouse.building.id { _ = try? holdings.remove(r.ref) }
        let location = storageCountry(warehouse.building) ?? ""
        for lot in warehouse.lots {
            var detail: [String: JSONValue] = [MarketStockDetail.good: .string(lot.good.rawValue), MarketStockDetail.quantity: .number(lot.quantity), MarketStockDetail.unitCost: .number(lot.unitCost),
                                               MarketStockDetail.week: .number(Double(lot.receivedWeek)), MarketStockDetail.warehouse: .number(Double(warehouse.building.id)), MarketStockDetail.value: .number(lot.value),
                                               MarketStockDetail.country: .string(lot.countryCode ?? (location.isEmpty ? homeCountryCode : location))]
            if let business = lot.businessID { detail[MarketStockDetail.business] = .number(Double(business)) }
            if let maker = lot.makerID { detail[MarketStockDetail.maker] = .number(Double(maker)) }
            try? holdings.add(HoldingRecord(ref: lot.assetRef, owner: playerOwner, detail: detail))
        }
        nextID = max(nextID, warehouse.nextLotID - 1, (warehouse.lots.map(\.id).max() ?? 0))
    }

    mutating func consumeStock(good: GoodID, quantity: Double, countryCode: String? = nil) -> (taken: [StockMovement], shortfall: Double) {
        var remaining = quantity
        var taken: [StockMovement] = []
        for entry in playerLots(of: good, countryCode: countryCode) where remaining > 0.000001 {
            let lot = entry.lot
            let amount = min(lot.quantity, remaining)
            remaining -= amount
            taken.append(StockMovement(good: good, quantity: amount, unitCost: lot.unitCost))
            if lot.quantity - amount > 0.000001 {
                setLotQuantity(lot, lot.quantity - amount)
            } else {
                _ = try? holdings.remove(lot.assetRef)
            }
        }
        return (taken, max(0, remaining))
    }

    mutating func setLotQuantity(_ lot: StockLot, _ quantity: Double) {
        setBuildingDetail(lot.assetRef, MarketStockDetail.quantity, .number(quantity))
        setBuildingDetail(lot.assetRef, MarketStockDetail.value, .number(quantity * lot.unitCost))
    }

    mutating func drawFromYard(good: GoodID, quantity: Double, into building: AssetRef, countryCode: String, business: Int) {
        var remaining = quantity
        for entry in playerLots(of: good, countryCode: countryCode, business: business) where entry.warehouse == Self.yardID && remaining > 0.000001 {
            let lot = entry.lot
            let amount = min(lot.quantity, remaining)
            remaining -= amount
            guard lot.quantity - amount > 0.000001, var detail = holdings.record(lot.assetRef)?.detail else {
                setBuildingDetail(lot.assetRef, MarketStockDetail.warehouse, .number(Double(building.id)))
                continue
            }
            setLotQuantity(lot, lot.quantity - amount)
            detail[MarketStockDetail.quantity] = .number(amount)
            detail[MarketStockDetail.value] = .number(amount * lot.unitCost)
            detail[MarketStockDetail.warehouse] = .number(Double(building.id))
            addHolding(.stockLot, owner: playerOwner, detail: detail)
        }
    }
}
