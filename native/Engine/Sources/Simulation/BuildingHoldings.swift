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
        let businessID = record.usedBy ?? 0
        let use: BuildingUse = businessID > 0 ? .usedByBusiness(businessID) : (d[BuiltDetail.use]?.decoded(as: BuildingUse.self) ?? .empty)
        return Building(id: record.ref.id, owner: record.owner, kind: kind, plot: plot, floors: d[BuiltDetail.floors]?.int ?? 1, luxury: d[BuiltDetail.luxury]?.int ?? 1,
                        extraRooms: d[BuiltDetail.extraRooms]?.int ?? 0, buildCost: d[BuiltDetail.buildCost]?.double ?? 0, condition: d[BuiltDetail.condition]?.double ?? 100,
                        insured: d[BuiltDetail.insured]?.bool ?? false, use: use)
    }

    public func buildingSpend(_ ref: AssetRef) -> Double {
        guard let record = holdings.record(ref) else { return 0 }
        return (building(ref)?.buildCost ?? 0) + (record.detail[BuildingDetail.spent]?.double ?? 0)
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
        holdings.record(ref)?.usedBy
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
        var business: Int?
        switch b.use {
        case .usedByBusiness(let id):
            business = id
            detail[BuiltDetail.use] = nil
            detail[BuildingDetail.placeKind] = .string(b.kind.rawValue)
            detail[BuildingDetail.squareMetres] = .number(b.plot.sizeM2)
            detail[BuildingDetail.city] = .string(b.plot.city)
            detail[BuildingDetail.country] = .string(b.plot.country)
            detail[BuildingDetail.title] = .string("\(b.kind.rawValue.capitalized) in \(b.plot.district)")
        case .empty:
            detail[BuiltDetail.use] = nil
            Self.clearBusinessKeys(&detail)
        case .rentedToTown, .rentedToPlayer, .ownerLivesIn:
            detail[BuiltDetail.use] = JSONValue(encoding: b.use)
            Self.clearBusinessKeys(&detail)
        }
        if holdings.contains(b.assetRef) {
            try? holdings.setDetail(b.assetRef, detail)
            if let business { try? holdings.assign(b.assetRef, toBusiness: business) } else { try? holdings.unassign(b.assetRef) }
        } else {
            try? holdings.add(HoldingRecord(ref: b.assetRef, owner: b.owner, usedBy: business, detail: detail))
        }
    }

    private static func clearBusinessKeys(_ detail: inout [String: JSONValue]) {
        for key in [BuildingDetail.placeKind, BuildingDetail.squareMetres, BuildingDetail.city, BuildingDetail.country, BuildingDetail.title, BuildingDetail.fitReady, BuildingDetail.movingIn] { detail[key] = nil }
    }

    mutating func setCold(_ ref: AssetRef, _ cold: Bool) {
        setBuildingDetail(ref, BuiltDetail.cold, cold ? .bool(true) : nil)
    }
}
