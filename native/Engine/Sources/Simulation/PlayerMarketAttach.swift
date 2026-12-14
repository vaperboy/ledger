import Foundation
import GameCore
import Businesses
import PlayerMarket

extension GameState {
    mutating func attachMarketAsset(_ ref: AssetRef, toBusiness businessID: Int, data: GameData) -> MarketError? {
        guard let record = holdings.record(ref), record.owner == playerOwner else { return .notOwned }
        guard ref.kind == .equipment || ref.kind == .vehicle else { return .invalidListing(.wrongAssets) }
        guard record.usedBy == nil else { return .assetNotIdle }
        guard (record.detail[MarketHoldingDetail.arrival]?.int ?? 0) <= marketToday else { return .inTransit }
        guard let company = company(businessID), company.status != .sold else { return .notOwned }
        if ref.kind == .vehicle {
            try? holdings.assign(ref, toBusiness: businessID)
            return nil
        }
        let parts = (record.detail[MarketHoldingDetail.model]?.string ?? "").split(separator: ".", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "eq", parts[1] == company.type,
              let spec = data.catalog[company.type]?.allEquipment.first(where: { $0.id == parts[2] }) else { return .unknownModel }
        var detail = record.detail
        detail[MachineDetail.line] = .string(spec.id)
        detail[MachineDetail.unit] = .number(Double(ref.id))
        for (key, value) in [("tc", 1.0), ("vis", 1.0), ("c0", 1.0), ("warr", 0.0), ("down", 0.0), ("rel", 1.0), ("cls", 1.0)] where detail[key] == nil { detail[key] = .number(value) }
        if detail[MachineDetail.bookValue] == nil { detail[MachineDetail.bookValue] = .number(0) }
        if detail[MachineDetail.machineCost] == nil { detail[MachineDetail.machineCost] = detail[MachineDetail.bookValue] }
        try? holdings.setDetail(ref, detail)
        try? holdings.assign(ref, toBusiness: businessID)
        var meta = equipmentMeta(of: businessID)
        if meta[spec.id] == nil {
            meta[spec.id] = .object(["cond": .number(detail["tc"]?.double ?? 1), "life": .number(spec.lifeYears), "_c": 1, "used": 0, "age": 0])
            storeEquipmentMeta(meta, of: businessID)
        }
        return nil
    }

    mutating func detachMarketAsset(_ ref: AssetRef) -> MarketError? {
        guard let record = holdings.record(ref), record.owner == playerOwner else { return .notOwned }
        guard let businessID = record.usedBy, ref.kind == .equipment || ref.kind == .vehicle else { return .assetNotIdle }
        tagMachineModel(ref)
        try? holdings.unassign(ref)
        guard ref.kind == .equipment, let line = record.detail[MachineDetail.line]?.string else { return nil }
        if machines(ofBusiness: businessID, line: line).isEmpty {
            var meta = equipmentMeta(of: businessID)
            meta[line] = nil
            storeEquipmentMeta(meta, of: businessID)
        }
        return nil
    }
}

public extension GameEngine {
    @discardableResult
    mutating func attachToBusiness(_ asset: AssetRef, companyID: Int) -> MarketActionResult {
        var result = MarketActionResult.done(listingID: nil)
        if state.marketWorld.market.isListed(asset) { return .refused(MarketError.alreadyListed.refusalText) }
        update { s, d, _ in
            if let error = s.attachMarketAsset(asset, toBusiness: companyID, data: d) { result = .refused(error.refusalText) }
        }
        return result
    }

    @discardableResult
    mutating func detachFromBusiness(_ asset: AssetRef) -> MarketActionResult {
        var result = MarketActionResult.done(listingID: nil)
        update { s, _, _ in
            if let error = s.detachMarketAsset(asset) { result = .refused(error.refusalText) }
        }
        return result
    }
}
