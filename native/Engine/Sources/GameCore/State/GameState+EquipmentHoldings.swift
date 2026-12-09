import Foundation

private enum EquipmentDetail {
    static let line = "line"
    static let record = "rec"
    static let units = "units"
    static let leased = "leased"
    static let leaseMonthly = "leaseMonthly"
    static let stock = "stock"
    static let facets = [record, units, leased, leaseMonthly]
}

extension GameState {
    private func equipmentLineRecords(_ businessID: Int) -> [HoldingRecord] {
        holdings.used(by: businessID, kind: .equipment)
    }

    private func equipmentFacet(_ businessID: Int, _ facet: String) -> JSONValue {
        var out: [String: JSONValue] = [:]
        for r in equipmentLineRecords(businessID) {
            let v = r.detail[facet] ?? .null
            if !v.isNull { out[r.detail[EquipmentDetail.line]?.string ?? ""] = v }
        }
        return .object(out)
    }

    private mutating func setEquipmentFacet(_ businessID: Int, _ facet: String, _ value: JSONValue) {
        let wanted = value.object
        for r in equipmentLineRecords(businessID) {
            let line = r.detail[EquipmentDetail.line]?.string ?? ""
            var detail = r.detail
            if let v = wanted[line], !v.isNull { detail[facet] = v } else { detail[facet] = nil }
            if EquipmentDetail.facets.allSatisfy({ detail[$0] == nil }) { try? holdings.remove(r.ref) } else { try? holdings.setDetail(r.ref, detail) }
        }
        let have = Set(equipmentLineRecords(businessID).compactMap { $0.detail[EquipmentDetail.line]?.string })
        for (line, v) in wanted.sorted(by: { $0.key < $1.key }) where !have.contains(line) && !v.isNull {
            let ref = equipmentLineRef(businessID: businessID, line: line)
            try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, usedBy: businessID, detail: [EquipmentDetail.line: .string(line), facet: v]))
        }
    }

    private func equipmentLineRef(businessID: Int, line: String) -> AssetRef {
        var hash = 7
        for byte in line.utf8 { hash = (hash &* 31 &+ Int(byte)) & 0x7fff_ffff }
        var id = businessID << 32 | hash
        while holdings.contains(AssetRef(kind: .equipment, id: id)) { id += 1 }
        return AssetRef(kind: .equipment, id: id)
    }

    public func equipmentRecords(of businessID: Int) -> JSONValue { equipmentFacet(businessID, EquipmentDetail.record) }
    public func equipmentUnits(of businessID: Int) -> JSONValue { equipmentFacet(businessID, EquipmentDetail.units) }
    public func leasedEquipment(of businessID: Int) -> JSONValue { equipmentFacet(businessID, EquipmentDetail.leased) }
    public func equipmentLeaseMonthly(of businessID: Int) -> JSONValue { equipmentFacet(businessID, EquipmentDetail.leaseMonthly) }

    public mutating func setEquipmentRecords(_ value: JSONValue, for businessID: Int) { setEquipmentFacet(businessID, EquipmentDetail.record, value) }
    public mutating func setEquipmentUnits(_ value: JSONValue, for businessID: Int) { setEquipmentFacet(businessID, EquipmentDetail.units, value) }
    public mutating func setLeasedEquipment(_ value: JSONValue, for businessID: Int) { setEquipmentFacet(businessID, EquipmentDetail.leased, value) }
    public mutating func setEquipmentLeaseMonthly(_ value: JSONValue, for businessID: Int) { setEquipmentFacet(businessID, EquipmentDetail.leaseMonthly, value) }

    public func vehicles(of businessID: Int) -> [JSONValue] {
        holdings.used(by: businessID, kind: .vehicle).filter { $0.detail[EquipmentDetail.stock] == nil }.map { JSONValue.object($0.detail) }
    }

    public func vehicleStock(of businessID: Int) -> [JSONValue] {
        holdings.used(by: businessID, kind: .vehicle).filter { $0.detail[EquipmentDetail.stock] != nil }.map { JSONValue.object($0.detail.filter { $0.key != EquipmentDetail.stock }) }
    }

    public mutating func setVehicles(_ list: [JSONValue], for businessID: Int) {
        replaceVehicles(list, for: businessID, stock: false)
    }

    public mutating func setVehicleStock(_ list: [JSONValue], for businessID: Int) {
        replaceVehicles(list, for: businessID, stock: true)
    }

    private mutating func replaceVehicles(_ list: [JSONValue], for businessID: Int, stock: Bool) {
        for r in holdings.used(by: businessID, kind: .vehicle) where (r.detail[EquipmentDetail.stock] != nil) == stock { try? holdings.remove(r.ref) }
        for v in list {
            var detail = v.object
            if stock { detail[EquipmentDetail.stock] = .bool(true) }
            let wanted = detail["id"]?.int ?? 0
            let ref = AssetRef(kind: .vehicle, id: wanted != 0 && !holdings.contains(AssetRef(kind: .vehicle, id: wanted)) ? wanted : makeID())
            detail["id"] = .number(Double(ref.id))
            try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, usedBy: businessID, detail: detail))
        }
    }

    public mutating func releaseEquipmentAndVehicles(of businessID: Int) {
        for r in holdings.used(by: businessID) where r.ref.kind == .equipment || r.ref.kind == .vehicle { try? holdings.remove(r.ref) }
        releaseBuildings(of: businessID)
    }

    public mutating func moveEquipmentAndVehicles(from sourceID: Int, to targetID: Int) {
        for r in holdings.used(by: sourceID) where r.ref.kind == .equipment || r.ref.kind == .vehicle { try? holdings.assign(r.ref, toBusiness: targetID) }
    }

    public mutating func idleEquipmentAndVehicles(of businessID: Int) {
        for r in holdings.used(by: businessID) where r.ref.kind == .equipment || r.ref.kind == .vehicle { try? holdings.unassign(r.ref) }
    }
}

extension GameState {
    public func equipmentHoldingRef(of businessID: Int, line: String) -> AssetRef? {
        holdings.used(by: businessID, kind: .equipment).first { $0.detail["line"]?.string == line }?.ref
    }
}
