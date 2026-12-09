import Foundation
import GameCore
import Property

enum BuiltDetail {
    static let kind = "bk"
    static let floors = "bf"
    static let luxury = "bl"
    static let extraRooms = "bx"
    static let buildCost = "bc"
    static let condition = "bq"
    static let plot = "bp"
    static let use = "bu"
    static let business = "bz"
    static let cold = "cold"
    static let insured = "insured"
    static let value = BuildingDetail.value
}

extension GameState {
    public func building(_ ref: AssetRef) -> Building? {
        guard ref.kind == .building, let record = holdings.record(ref), record.owner == playerOwner else { return nil }
        return building(record)
    }

    func building(_ record: HoldingRecord) -> Building? {
        let d = record.detail
        guard record.ref.kind == .building, let kind = d[BuiltDetail.kind].flatMap({ BuildingKind(rawValue: $0.string) }),
              let plot = d[BuiltDetail.plot]?.decoded(as: Plot.self) else { return nil }
        let businessID = d[BuiltDetail.business]?.int ?? 0
        let use: BuildingUse = businessID > 0 ? .usedByBusiness(businessID) : (d[BuiltDetail.use]?.decoded(as: BuildingUse.self) ?? .empty)
        return Building(id: record.ref.id, owner: record.owner, kind: kind, plot: plot, floors: d[BuiltDetail.floors]?.int ?? 1, luxury: d[BuiltDetail.luxury]?.int ?? 1,
                        extraRooms: d[BuiltDetail.extraRooms]?.int ?? 0, buildCost: d[BuiltDetail.buildCost]?.double ?? 0, condition: d[BuiltDetail.condition]?.double ?? 100,
                        insured: d[BuiltDetail.insured]?.bool ?? false, use: use)
    }

    public func buildingsOwned() -> [Building] {
        holdings.held(by: playerOwner, kind: .building).compactMap { building($0) }.sorted { $0.id < $1.id }
    }

    public func buildingValue(_ ref: AssetRef) -> Double {
        holdings.record(ref)?.detail[BuiltDetail.value]?.double ?? 0
    }

    public func isCold(_ ref: AssetRef) -> Bool {
        holdings.record(ref)?.detail[BuiltDetail.cold]?.bool ?? false
    }

    public func businessUsing(_ ref: AssetRef) -> Int? {
        let id = holdings.record(ref)?.detail[BuiltDetail.business]?.int ?? 0
        return id > 0 ? id : nil
    }

    mutating func writeBuilding(_ b: Building, value: Double) {
        var detail = holdings.record(b.assetRef)?.detail ?? [:]
        detail[BuiltDetail.kind] = .string(b.kind.rawValue)
        detail[BuiltDetail.floors] = .number(Double(b.floors))
        detail[BuiltDetail.luxury] = .number(Double(b.luxury))
        detail[BuiltDetail.extraRooms] = .number(Double(b.extraRooms))
        detail[BuiltDetail.buildCost] = .number(b.buildCost)
        detail[BuiltDetail.condition] = .number(b.condition)
        detail[BuiltDetail.plot] = JSONValue(encoding: b.plot)
        detail[BuiltDetail.insured] = .bool(b.insured)
        detail[BuiltDetail.value] = .number(value)
        switch b.use {
        case .usedByBusiness(let id): detail[BuiltDetail.business] = .number(Double(id)); detail[BuiltDetail.use] = nil
        case .empty: detail[BuiltDetail.business] = nil; detail[BuiltDetail.use] = nil
        case .rentedToTown, .rentedToPlayer, .ownerLivesIn: detail[BuiltDetail.business] = nil; detail[BuiltDetail.use] = JSONValue(encoding: b.use)
        }
        if holdings.contains(b.assetRef) {
            try? holdings.setDetail(b.assetRef, detail)
        } else {
            try? holdings.add(HoldingRecord(ref: b.assetRef, owner: b.owner, detail: detail))
        }
    }

    mutating func setCold(_ ref: AssetRef, _ cold: Bool) {
        setBuildingDetail(ref, BuiltDetail.cold, cold ? .bool(true) : nil)
    }
}
