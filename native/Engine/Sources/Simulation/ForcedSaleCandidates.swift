import Countries
import Foundation
import GameCore
import Finance
import Businesses

enum ForcedSaleTier: Int, CaseIterable, Comparable, Sendable {
    case idleStock, idleEquipment, emptyBuilding, runningBusiness

    static func < (a: ForcedSaleTier, b: ForcedSaleTier) -> Bool { a.rawValue < b.rawValue }
}

enum ForcedSaleItem: Equatable, Sendable {
    case idleHolding(AssetRef)
    case businessStock(Int)
    case businessEquipment(Int)
    case businessBuilding(Int)
    case runningBusiness(Int)
}

struct ForcedSaleCandidate: Equatable, Sendable {
    var tier: ForcedSaleTier
    var item: ForcedSaleItem
    var name: String
    var value: Double
}

enum ForcedSaleCandidates {
    static func all(_ s: GameState) -> [ForcedSaleCandidate] {
        var found = idleHoldings(s) + idleBusinessThings(s) + runningBusinesses(s)
        found = found.filter { $0.value >= 1 }
        return found.sorted { a, b in
            if a.tier != b.tier { return a.tier < b.tier }
            if a.value != b.value { return a.tier == .runningBusiness ? a.value < b.value : a.value > b.value }
            return a.name < b.name
        }
    }

    static func stockLotValue(_ record: HoldingRecord) -> Double {
        let quantity = record.detail[MarketStockDetail.quantity]?.double ?? 0
        let unitCost = record.detail[MarketStockDetail.unitCost]?.double ?? 0
        return (quantity * unitCost).finiteOrZero
    }

    static func notRunning(_ co: Company) -> Bool { co.status == .closed || co.status == .setup }

    private static func idleHoldings(_ s: GameState) -> [ForcedSaleCandidate] {
        s.holdings.idle(of: s.playerOwner).compactMap { record in
            switch record.ref.kind {
            case .stockLot:
                guard s.isFreeStock(record.detail[MarketStockDetail.business]?.int) else { return nil }
                return ForcedSaleCandidate(tier: .idleStock, item: .idleHolding(record.ref), name: "unused stock", value: stockLotValue(record))
            case .equipment:
                return ForcedSaleCandidate(tier: .idleEquipment, item: .idleHolding(record.ref), name: "an unused machine", value: record.securityValue)
            case .vehicle:
                return ForcedSaleCandidate(tier: .idleEquipment, item: .idleHolding(record.ref), name: "an unused vehicle", value: record.securityValue)
            case .building:
                return ForcedSaleCandidate(tier: .emptyBuilding, item: .idleHolding(record.ref), name: "an empty building", value: record.securityValue)
            default:
                return nil
            }
        }
    }

    private static func idleBusinessThings(_ s: GameState) -> [ForcedSaleCandidate] {
        var out: [ForcedSaleCandidate] = []
        for co in s.companies where co.status.isLive && notRunning(co) {
            out.append(ForcedSaleCandidate(tier: .idleStock, item: .businessStock(co.id), name: "the stock of \(co.name)", value: co.inventory))
            out.append(ForcedSaleCandidate(tier: .idleEquipment, item: .businessEquipment(co.id), name: "the machines and vehicles of \(co.name)",
                                           value: CompanyFigures.equipmentBookValue(co, in: s)))
            out.append(ForcedSaleCandidate(tier: .emptyBuilding, item: .businessBuilding(co.id), name: "the building of \(co.name)", value: s.ownedBuildingValue(ofBusiness: co.id)))
        }
        return out
    }

    private static func runningBusinesses(_ s: GameState) -> [ForcedSaleCandidate] {
        s.companies.filter { $0.status == .open }.map {
            ForcedSaleCandidate(tier: .runningBusiness, item: .runningBusiness($0.id), name: $0.name, value: CompanyFigures.assets($0, in: s))
        }
    }
}
