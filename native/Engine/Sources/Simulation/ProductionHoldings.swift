import Foundation
import GameCore
import Property
import Production

public struct ProductionLineRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var building: Int
    public var recipeID: String
    public var lastBatches: Int
    public var lastLimit: ProductionLimit
    public var workerCount: Int

    public var buildingRef: AssetRef { AssetRef(kind: .building, id: building) }
}

enum ProductionMachineDetail {
    static let kind = "pm"
    static let condition = "pc"
    static let building = "at"
    static let line = "ln"
    static let value = BuildingDetail.value
    static let paid = "pp"
}

enum WorkerDetail {
    static let line = "ln"
}

extension GameState {
    public var productionLines: [ProductionLineRecord] {
        get { (rest[StateKey.productionLines] ?? .null).decoded(as: [ProductionLineRecord].self) ?? [] }
        set { rest[StateKey.productionLines] = newValue.isEmpty ? nil : JSONValue(encoding: newValue) }
    }

    public func productionLine(_ id: Int) -> ProductionLineRecord? {
        productionLines.first { $0.id == id }
    }

    func machineRecords(inLine lineID: Int) -> [HoldingRecord] {
        holdings.held(by: playerOwner, kind: .equipment).filter { $0.detail[ProductionMachineDetail.line]?.int == lineID && $0.detail[ProductionMachineDetail.kind] != nil }.sorted { $0.ref.id < $1.ref.id }
    }

    public func machineCount(inLine lineID: Int) -> Int { machineRecords(inLine: lineID).count }

    func machines(inLine lineID: Int) -> [ProductionMachine] {
        machineRecords(inLine: lineID).compactMap { record in
            ProductionMachineKind(rawValue: record.detail[ProductionMachineDetail.kind]?.string ?? "").map {
                ProductionMachine(id: record.ref.id, kind: $0, condition: record.detail[ProductionMachineDetail.condition]?.double ?? 1)
            }
        }
    }

    public func machineCondition(_ id: Int) -> Double? {
        holdings.record(AssetRef(kind: .equipment, id: id))?.detail[ProductionMachineDetail.condition]?.double
    }

    mutating func addMachine(kind: ProductionMachineKind, lineID: Int, buildingID: Int, value: Double) -> AssetRef {
        let ref = AssetRef(kind: .equipment, id: makeID())
        let detail: [String: JSONValue] = [ProductionMachineDetail.kind: .string(kind.rawValue), ProductionMachineDetail.condition: .number(1), ProductionMachineDetail.building: .number(Double(buildingID)),
                                           ProductionMachineDetail.line: .number(Double(lineID)), ProductionMachineDetail.value: .number(value), ProductionMachineDetail.paid: .number(value)]
        try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, detail: detail))
        return ref
    }

    mutating func store(machines: [ProductionMachine], catalogue: ProductionCatalogue) {
        for machine in machines {
            let ref = AssetRef(kind: .equipment, id: machine.id)
            setBuildingDetail(ref, ProductionMachineDetail.condition, .number(machine.condition))
            setBuildingDetail(ref, ProductionMachineDetail.value, .number((holdings.record(ref)?.detail[ProductionMachineDetail.paid]?.double ?? catalogue.machineSpec(machine.kind)?.purchasePrice ?? 0) * machine.condition))
        }
    }

    func workers(inLine lineID: Int, business: Int, wagePerHourBasis hours: Double) -> [ProductionWorker] {
        staff(ofBusiness: business).filter { $0.int(WorkerDetail.line) == lineID }.sorted { $0.id < $1.id }.map {
            ProductionWorker(id: $0.id, hourlyWage: $0.monthlyWage * 12 / 52 / max(hours, 1))
        }
    }

    mutating func assignWorker(personID: Int, business: Int, lineID: Int?) -> Bool {
        guard var member = staff(ofBusiness: business).first(where: { $0.id == personID }) else { return false }
        if let lineID { member.set(WorkerDetail.line, lineID) } else { member.raw[WorkerDetail.line] = nil }
        hireStaff(member, intoBusiness: business)
        return true
    }
}
