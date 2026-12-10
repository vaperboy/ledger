import Foundation

public enum MachineDetail {
    public static let line = "line"
    public static let unit = "u"
    public static let bookValue = "mbv"
    public static let machineCost = "mcost"
    static let hidden: Set<String> = [line, bookValue, machineCost]
}

enum LineKey {
    static let meta = "eqm"
    static let leased = "eql"
    static let leaseMonthly = "eqlm"
    static let aggregated: Set<String> = ["n", "bv", "cost"]
    static let fitOut = "fit"
}

extension GameState {
    static func isMachineLine(_ line: String, _ record: JSONValue) -> Bool {
        line != LineKey.fitOut && record["sub"].isNull && record["soft"].isNull
    }

    public func machines(ofBusiness businessID: Int, line: String) -> [HoldingRecord] {
        holdings.used(by: businessID, kind: .equipment).filter { $0.detail[MachineDetail.line]?.string == line }.sorted { $0.ref.id < $1.ref.id }
    }

    private func machinesByLine(_ businessID: Int) -> [String: [HoldingRecord]] {
        var out: [String: [HoldingRecord]] = [:]
        for r in holdings.used(by: businessID, kind: .equipment) {
            out[r.detail[MachineDetail.line]?.string ?? "", default: []].append(r)
        }
        return out.mapValues { $0.sorted { $0.ref.id < $1.ref.id } }
    }

    public func equipmentMeta(of businessID: Int) -> [String: JSONValue] { companyObject(businessID, LineKey.meta) }

    public mutating func storeEquipmentMeta(_ meta: [String: JSONValue], of businessID: Int) { storeCompanyObject(businessID, LineKey.meta, meta) }

    private func companyObject(_ businessID: Int, _ key: String) -> [String: JSONValue] {
        companyIndex(businessID).map { companies[$0].raw[key]?.object ?? [:] } ?? [:]
    }

    private mutating func storeCompanyObject(_ businessID: Int, _ key: String, _ object: [String: JSONValue]) {
        guard let i = companyIndex(businessID) else { return }
        companies[i].raw[key] = object.isEmpty ? nil : .object(object)
    }

    public func equipmentRecords(of businessID: Int) -> JSONValue {
        let byLine = machinesByLine(businessID)
        let meta = companyObject(businessID, LineKey.meta)
        var out: [String: JSONValue] = [:]
        for line in Set(byLine.keys).union(meta.keys) {
            var record = meta[line]?.object ?? [:]
            if let machines = byLine[line], !machines.isEmpty {
                record["n"] = .number(Double(machines.count))
                record["bv"] = .number(machines.reduce(0) { $0 + ($1.detail[MachineDetail.bookValue]?.double ?? 0) })
                record["cost"] = .number(machines.reduce(0) { $0 + ($1.detail[MachineDetail.machineCost]?.double ?? 0) })
            } else if record["n"] == nil && Self.isMachineLine(line, .object(record)) {
                continue
            }
            out[line] = .object(record)
        }
        return .object(out)
    }

    public func equipmentUnits(of businessID: Int) -> JSONValue {
        var out: [String: JSONValue] = [:]
        for (line, machines) in machinesByLine(businessID) where !machines.isEmpty {
            out[line] = .array(machines.map { unitJSON($0) })
        }
        return .object(out)
    }

    public func leasedEquipment(of businessID: Int) -> JSONValue { .object(companyObject(businessID, LineKey.leased)) }
    public func equipmentLeaseMonthly(of businessID: Int) -> JSONValue { .object(companyObject(businessID, LineKey.leaseMonthly)) }

    public mutating func setLeasedEquipment(_ value: JSONValue, for businessID: Int) {
        storeCompanyObject(businessID, LineKey.leased, value.object.filter { !$0.value.isNull })
    }

    public mutating func setEquipmentLeaseMonthly(_ value: JSONValue, for businessID: Int) {
        storeCompanyObject(businessID, LineKey.leaseMonthly, value.object.filter { !$0.value.isNull })
    }

    public func equipmentHoldingRef(of businessID: Int, line: String) -> AssetRef? {
        machines(ofBusiness: businessID, line: line).first?.ref
    }

    private func unitJSON(_ record: HoldingRecord) -> JSONValue {
        .object(record.detail.filter { !MachineDetail.hidden.contains($0.key) })
    }

    public mutating func setEquipmentRecords(_ value: JSONValue, for businessID: Int) {
        let wanted = value.object.filter { !$0.value.isNull }
        let current = equipmentRecords(of: businessID).object
        var meta = companyObject(businessID, LineKey.meta)
        for line in Set(current.keys).union(meta.keys).sorted() where wanted[line] == nil {
            removeMachines(ofBusiness: businessID, line: line)
            meta[line] = nil
        }
        for (line, record) in wanted.sorted(by: { $0.key < $1.key }) where current[line] != record {
            writeLine(businessID, line: line, record: record, meta: &meta)
        }
        storeCompanyObject(businessID, LineKey.meta, meta)
    }

    private mutating func removeMachines(ofBusiness businessID: Int, line: String) {
        for r in machines(ofBusiness: businessID, line: line) { try? holdings.remove(r.ref) }
    }

    private mutating func writeLine(_ businessID: Int, line: String, record: JSONValue, meta: inout [String: JSONValue]) {
        guard Self.isMachineLine(line, record) else {
            removeMachines(ofBusiness: businessID, line: line)
            meta[line] = record
            return
        }
        let count = max(0, Int(saturating: jsRound(record["n"].double)))
        var machines = machines(ofBusiness: businessID, line: line)
        while machines.count > count { if let last = machines.popLast() { try? holdings.remove(last.ref) } }
        while machines.count < count {
            machines.append(addGenericMachine(businessID, line: line, record: record, count: count))
        }
        let shareBook = count > 0 ? record["bv"].double / Double(count) : 0
        let shareCost = count > 0 ? record["cost"].double / Double(count) : 0
        for m in machines where m.detail[MachineDetail.bookValue]?.double != shareBook || m.detail[MachineDetail.machineCost]?.double != shareCost {
            var detail = m.detail
            detail[MachineDetail.bookValue] = .number(shareBook)
            detail[MachineDetail.machineCost] = .number(shareCost)
            try? holdings.setDetail(m.ref, detail)
        }
        var kept = record.object
        if count > 0 { for key in LineKey.aggregated { kept[key] = nil } }
        meta[line] = .object(kept)
    }

    private mutating func addGenericMachine(_ businessID: Int, line: String, record: JSONValue, count: Int) -> HoldingRecord {
        let id = makeID()
        let condition = record["cond"].double
        let detail: [String: JSONValue] = [
            MachineDetail.unit: .number(Double(id)), "src": "old", "nm": .string(record["mods"].array.first?["nm"].string ?? ""),
            "yr": .number(Double(GameCalendar.year(week: week) - 1)), "tc": .number(condition), "vis": .number(condition), "c0": .number(condition), "warr": 0,
            "price": .number(jsRound(record["cost"].double / max(1, Double(count)))), "down": 0, "rel": .number(record["rel"].isNull ? 1 : record["rel"].double),
            MachineDetail.line: .string(line), MachineDetail.bookValue: 0, MachineDetail.machineCost: 0
        ]
        let machine = HoldingRecord(ref: AssetRef(kind: .equipment, id: id), owner: playerOwner, usedBy: businessID, detail: detail)
        try? holdings.add(machine)
        return machine
    }

    public mutating func setEquipmentUnits(_ value: JSONValue, for businessID: Int) {
        let wanted = value.object
        let byLine = machinesByLine(businessID)
        var meta = companyObject(businessID, LineKey.meta)
        for line in byLine.keys.sorted() where wanted[line] == nil { removeMachines(ofBusiness: businessID, line: line) }
        for (line, list) in wanted.sorted(by: { $0.key < $1.key }) {
            writeUnits(businessID, line: line, units: list.array, existing: byLine[line] ?? [])
        }
        for line in meta.keys.sorted() where machines(ofBusiness: businessID, line: line).isEmpty && byLine[line] != nil {
            for key in LineKey.aggregated { meta[line]?[key] = nil }
            if meta[line]?.object.isEmpty == true { meta[line] = nil }
        }
        storeCompanyObject(businessID, LineKey.meta, meta)
    }

    private mutating func writeUnits(_ businessID: Int, line: String, units: [JSONValue], existing: [HoldingRecord]) {
        let keptIDs = Set(units.map { $0[MachineDetail.unit].int })
        for r in existing where !keptIDs.contains(r.ref.id) { try? holdings.remove(r.ref) }
        let held = Dictionary(uniqueKeysWithValues: existing.map { ($0.ref.id, $0) })
        let averageBook = existing.isEmpty ? 0 : existing.reduce(0) { $0 + ($1.detail[MachineDetail.bookValue]?.double ?? 0) } / Double(existing.count)
        let averageCost = existing.isEmpty ? 0 : existing.reduce(0) { $0 + ($1.detail[MachineDetail.machineCost]?.double ?? 0) } / Double(existing.count)
        for unit in units {
            var detail = unit.object
            let wantedID = detail[MachineDetail.unit]?.int ?? 0
            if let record = held[wantedID] {
                detail[MachineDetail.line] = .string(line)
                detail[MachineDetail.bookValue] = record.detail[MachineDetail.bookValue]
                detail[MachineDetail.machineCost] = record.detail[MachineDetail.machineCost]
                if record.detail != detail { try? holdings.setDetail(record.ref, detail) }
                continue
            }
            let id = wantedID != 0 && !holdings.contains(AssetRef(kind: .equipment, id: wantedID)) ? wantedID : makeID()
            detail[MachineDetail.unit] = .number(Double(id))
            detail[MachineDetail.line] = .string(line)
            detail[MachineDetail.bookValue] = .number(averageBook)
            detail[MachineDetail.machineCost] = .number(averageCost)
            try? holdings.add(HoldingRecord(ref: AssetRef(kind: .equipment, id: id), owner: playerOwner, usedBy: businessID, detail: detail))
        }
    }
}
