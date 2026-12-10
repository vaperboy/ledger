import Foundation

private enum VehicleDetail {
    static let stock = "stock"
}

extension GameState {
    public func vehicles(of businessID: Int) -> [JSONValue] {
        holdings.used(by: businessID, kind: .vehicle).filter { $0.detail[VehicleDetail.stock] == nil }.map { JSONValue.object($0.detail) }
    }

    public func vehicleStock(of businessID: Int) -> [JSONValue] {
        holdings.used(by: businessID, kind: .vehicle).filter { $0.detail[VehicleDetail.stock] != nil }.map { JSONValue.object($0.detail.filter { $0.key != VehicleDetail.stock }) }
    }

    public mutating func setVehicles(_ list: [JSONValue], for businessID: Int) {
        replaceVehicles(list, for: businessID, stock: false)
    }

    public mutating func setVehicleStock(_ list: [JSONValue], for businessID: Int) {
        replaceVehicles(list, for: businessID, stock: true)
    }

    private mutating func replaceVehicles(_ list: [JSONValue], for businessID: Int, stock: Bool) {
        for r in holdings.used(by: businessID, kind: .vehicle) where (r.detail[VehicleDetail.stock] != nil) == stock { try? holdings.remove(r.ref) }
        for v in list {
            var detail = v.object
            if stock { detail[VehicleDetail.stock] = .bool(true) }
            let wanted = detail["id"]?.int ?? 0
            let ref = AssetRef(kind: .vehicle, id: wanted != 0 && !holdings.contains(AssetRef(kind: .vehicle, id: wanted)) ? wanted : makeID())
            detail["id"] = .number(Double(ref.id))
            try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, usedBy: businessID, detail: detail))
        }
    }

    public mutating func releaseEquipmentAndVehicles(of businessID: Int) {
        for r in holdings.used(by: businessID) where r.ref.kind == .equipment || r.ref.kind == .vehicle { try? holdings.remove(r.ref) }
        clearEquipmentLines(of: businessID)
    }

    public mutating func moveEquipmentAndVehicles(from sourceID: Int, to targetID: Int) {
        for r in holdings.used(by: sourceID) where r.ref.kind == .equipment || r.ref.kind == .vehicle { try? holdings.assign(r.ref, toBusiness: targetID) }
        moveEquipmentLines(from: sourceID, to: targetID)
    }

    public mutating func idleEquipmentAndVehicles(of businessID: Int) {
        for r in holdings.used(by: businessID) where r.ref.kind == .equipment || r.ref.kind == .vehicle { try? holdings.unassign(r.ref) }
    }

    public mutating func clearEquipmentLines(of businessID: Int) {
        guard let i = companyIndex(businessID) else { return }
        for key in [LineKey.meta, LineKey.leased, LineKey.leaseMonthly] { companies[i].raw[key] = nil }
    }

    mutating func moveEquipmentLines(from sourceID: Int, to targetID: Int) {
        guard let source = companyIndex(sourceID), let target = companyIndex(targetID) else { return }
        for key in [LineKey.meta, LineKey.leased, LineKey.leaseMonthly] {
            var merged = companies[target].raw[key]?.object ?? [:]
            for (line, value) in companies[source].raw[key]?.object ?? [:] where merged[line] == nil { merged[line] = value }
            companies[target].raw[key] = merged.isEmpty ? nil : .object(merged)
            companies[source].raw[key] = nil
        }
    }
}
