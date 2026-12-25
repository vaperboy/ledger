import Foundation
import GameCore
import Businesses
import Countries
import PlayerMarket

public enum ClosingSaleRules {
    public static let lowShare = 0.5
    public static let highShare = 0.7
    public static let days = 3
    static let tag = "bargain"
    static let vehicleStock = "stock"

    public static func price(reference: Double, share: Double) -> Double {
        CentRounding.cents(reference * min(highShare, max(lowShare, share)))
    }
}

public struct ClosingSaleMachine: Equatable, Identifiable, Sendable {
    public var ref: AssetRef
    public var model: String
    public var name: String
    public var companyID: Int
    public var companyName: String
    public var ageYears: Int
    public var reference: Double

    public var id: String { "\(ref.kind.rawValue).\(ref.id)" }
}

public struct ClosingSaleStock: Equatable, Identifiable, Sendable {
    public var good: GoodID
    public var name: String
    public var companyID: Int
    public var companyName: String
    public var countryCode: String
    public var quantity: Int
    public var reference: Double

    public var id: String { "\(companyID).\(countryCode).\(good.rawValue)" }
}

extension GameState {
    func keptMachines(of businessID: Int) -> [HoldingRecord] {
        let held = holdings.used(by: businessID, kind: .equipment) + holdings.used(by: businessID, kind: .vehicle)
        return held.filter { $0.owner == playerOwner && $0.detail[ClosingSaleRules.vehicleStock] == nil && $0.detail["mode"]?.string != "lease" }
    }

    func keptMachineValue(of businessID: Int) -> Double {
        keptMachines(of: businessID).reduce(0) { $0 + ($1.detail[$1.ref.kind == .vehicle ? "bv" : MachineDetail.bookValue]?.double ?? 0) }
    }

    mutating func keepMachines(of businessID: Int) {
        for record in keptMachines(of: businessID) {
            guard tagMachineModel(record.ref) != nil else { continue }
            setBuildingDetail(record.ref, ClosingSaleRules.tag, .number(Double(businessID)))
            try? holdings.unassign(record.ref)
        }
    }

    mutating func receiveMarketMachine(tradeID: String, model: String, kind: String, serverID: Int, ageYears: Int, price: Double) {
        var mirror = serverGoodsMirror
        let applied = "\(tradeID).\(serverID)"
        guard !tradeID.isEmpty, !model.isEmpty, !mirror.appliedTrades.contains(applied), let assetKind = AssetKind(rawValue: kind), assetKind == .equipment || assetKind == .vehicle else { return }
        mirror.appliedTrades.append(applied)
        if mirror.appliedTrades.count > Self.appliedTradesKept { mirror.appliedTrades.removeFirst(mirror.appliedTrades.count - Self.appliedTradesKept) }
        serverGoodsMirror = mirror
        let id = serverID > 0 && !holdings.contains(AssetRef(kind: assetKind, id: serverID)) ? serverID : makeID()
        let value = price.isFinite ? max(0, price) : 0
        let parts = model.split(separator: ".", maxSplits: 2).map(String.init)
        var detail: [String: JSONValue] = ["id": .number(Double(id)), MarketHoldingDetail.model: .string(model),
                                           MarketHoldingDetail.age: .number(Double(GameCalendar.year(week: week) - max(0, ageYears)))]
        if assetKind == .vehicle {
            detail["model"] = .string(parts.last ?? model)
            detail["bv"] = .number(value)
            detail["cost"] = .number(value)
            detail["cond"] = 0.9
        } else {
            detail[MachineDetail.unit] = .number(Double(id))
            detail[MachineDetail.line] = .string(parts.last ?? model)
            detail[MachineDetail.bookValue] = .number(value)
            detail[MachineDetail.machineCost] = .number(value)
            detail["tc"] = 0.9
            detail["u"] = 0
        }
        try? holdings.add(HoldingRecord(ref: AssetRef(kind: assetKind, id: id), owner: playerOwner, detail: detail))
    }

    mutating func dropMirroredPlaceListing(_ serverID: String) {
        var mirror = serverGoodsMirror
        guard let localID = mirror.places?[serverID] else { return }
        var world = marketWorld
        world.market.listings.removeAll { $0.id == localID }
        marketWorld = world
        mirror.places?[serverID] = nil
        serverGoodsMirror = mirror
    }

    func isClosedBusiness(_ id: Int) -> Bool { company(id).map { !$0.status.isLive } == true }
}

public extension GameEngine {
    func hasKeepableMachines(companyID: Int) -> Bool { !state.keptMachines(of: companyID).isEmpty }

    func closingSaleMachines() -> [ClosingSaleMachine] {
        let catalog = MarketCatalog(state: state, data: data)
        let market = state.marketWorld.market
        let held = state.holdings.held(by: state.playerOwner, kind: .equipment) + state.holdings.held(by: state.playerOwner, kind: .vehicle)
        return held.compactMap { record -> ClosingSaleMachine? in
            guard record.usedBy == nil, let company = record.detail[ClosingSaleRules.tag]?.int, state.isClosedBusiness(company), !market.isListed(record.ref),
                  let key = state.marketMachineKey(record.ref) else { return nil }
            let age = state.marketAgeYears(record.ref)
            guard let band = marketReference(machineModel: key.rawValue, ageYears: age, countryCode: state.homeCountryCode) else { return nil }
            return ClosingSaleMachine(ref: record.ref, model: key.rawValue, name: catalog.modelName(key.rawValue), companyID: company, companyName: state.company(company)?.name ?? "",
                                      ageYears: age, reference: band.referencePrice)
        }.sorted { ($0.name, $0.ref.id) < ($1.name, $1.ref.id) }
    }

    func closingSaleStock() -> [ClosingSaleStock] {
        let catalog = MarketCatalog(state: state, data: data)
        return marketSellableGoods().compactMap { good -> ClosingSaleStock? in
            let lots = state.holdings.held(by: state.playerOwner, kind: .stockLot).filter { record in
                record.detail[MarketStockDetail.good]?.string == good.good.rawValue
                    && (record.detail[MarketStockDetail.country]?.string ?? state.homeCountryCode) == good.countryCode
                    && (record.detail[MarketStockDetail.business]?.int).map { state.isClosedBusiness($0) } == true
            }
            guard let company = lots.first?.detail[MarketStockDetail.business]?.int else { return nil }
            let closed = Int(lots.reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) })
            let quantity = min(good.quantity, closed)
            guard quantity > 0 else { return nil }
            return ClosingSaleStock(good: good.good, name: catalog.production.good(good.good)?.name ?? good.name, companyID: company, companyName: state.company(company)?.name ?? "",
                                    countryCode: good.countryCode, quantity: quantity, reference: good.band.referencePrice)
        }
    }

    func closedCompanyIDs() -> [Int] { state.companies.filter { !$0.status.isLive }.map(\.id) }

    mutating func receiveMarketMachine(tradeID: String, model: String, kind: String, serverID: Int, ageYears: Int, price: Double) {
        update { s, _, _ in s.receiveMarketMachine(tradeID: tradeID, model: model, kind: kind, serverID: serverID, ageYears: ageYears, price: price) }
    }
}

public extension GameEngine {
    func marketModelName(_ model: String) -> String { MarketCatalog(state: state, data: data).modelName(model) }

    func marketGoodName(_ good: String) -> String { MarketCatalog(state: state, data: data).production.good(GoodID(rawValue: good))?.name ?? good }
}
