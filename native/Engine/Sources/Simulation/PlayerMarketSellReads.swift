import Foundation
import GameCore
import Businesses
import Events
import PlayerMarket

public enum MarketMachineState: Equatable, Sendable {
    case inTransit(daysLeft: Int)
    case idle
    case working(companyID: Int, companyName: String)
}

public enum MarketMachineRule {
    public static func isOffered(state: MarketMachineState, isListed: Bool) -> Bool {
        if isListed { return false }
        if case .working = state { return false }
        return true
    }
}

public struct MarketAttachTarget: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
}

public struct MarketWorkingMachines: Equatable, Sendable {
    public var count: Int
    public var companyIDs: [Int]
    public var companyNames: [String]
}

public struct MarketSellableGood: Equatable, Sendable, Identifiable {
    public var good: GoodID
    public var name: String
    public var unitName: String
    public var countryCode: String
    public var quantity: Int
    public var unitCost: Double
    public var band: MarketReferenceBand
    public var block: String?

    public var id: String { good.rawValue + "." + countryCode }
}

public struct MarketOwnedMachine: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var name: String
    public var isVehicle: Bool
    public var ageYears: Int
    public var state: MarketMachineState
    public var band: MarketReferenceBand?
    public var block: String?
    public var attachTargets: [MarketAttachTarget]

    public var id: Int { ref.id }
}

public struct MarketSellableProperty: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var title: String
    public var countryCode: String
    public var usage: String
    public var saleBand: MarketReferenceBand
    public var saleBlock: String?

    public var id: Int { ref.id }
    public var isPlot: Bool { ref.kind == .plot }
}

public struct MarketSellableBusiness: Equatable, Sendable, Identifiable {
    public var companyID: Int
    public var name: String
    public var countryCode: String
    public var buildingCount: Int
    public var machineCount: Int
    public var staffCount: Int
    public var loanCount: Int
    public var loanBalance: Double
    public var band: MarketReferenceBand
    public var block: String?
    public var largestShare: Int
    public var shareBlock: String?

    public var id: Int { companyID }
    public var canSellWhole: Bool { block == nil }
    public var percentCeiling: Int { canSellWhole ? 100 : max(1, largestShare) }
}

public extension GameEngine {
    func marketSellableGoods() -> [MarketSellableGood] {
        let catalog = MarketCatalog(state: state, data: data)
        var held: [String: (good: GoodID, country: String, quantity: Double, cost: Double)] = [:]
        for lot in state.holdings.held(by: state.playerOwner, kind: .stockLot) {
            guard let key = lot.detail[MarketStockDetail.good]?.string, !key.isEmpty else { continue }
            let country = lot.detail[MarketStockDetail.country]?.string ?? state.homeCountryCode
            let quantity = lot.detail[MarketStockDetail.quantity]?.double ?? 0
            let unit = lot.detail[MarketStockDetail.unitCost]?.double ?? 0
            let id = key + "." + country
            var entry = held[id] ?? (GoodID(rawValue: key), country, 0, 0)
            entry.quantity += quantity
            entry.cost += quantity * unit
            held[id] = entry
        }
        let inputsOnly: Set<GoodID> = Set(state.companies.filter { $0.status.isLive }.flatMap { co in (GoodsUse.plan(co.type)?.weights.map { $0.good } ?? []) + FarmFactory.weeklyInputs(state, co).map { $0.good } })
        let ownMake: Set<GoodID> = Set(state.holdings.held(by: state.playerOwner, kind: .stockLot).filter { $0.detail[MarketStockDetail.maker] != nil }
            .compactMap { $0.detail[MarketStockDetail.good].map { GoodID(rawValue: $0.string) } })
        let setAside = Set(state.listedGoodsHolds.map(\.listingID))
        let live = state.marketWorld.market.listings.filter { $0.seller == state.playerOwner && $0.kind == .goods && $0.isLive(on: state.marketToday) && !setAside.contains($0.id) }
        return held.values.compactMap { entry -> MarketSellableGood? in
            let listed = live.filter { $0.good == entry.good && $0.countryCode == entry.country }.reduce(0) { $0 + $1.quantity }
            let free = Int(entry.quantity) - listed
            guard free > 0, ownMake.contains(entry.good) || !inputsOnly.contains(entry.good), let info = catalog.production.good(entry.good), let band = marketReference(good: entry.good, countryCode: entry.country) else { return nil }
            var trial = self
            var block: String?
            if case .refused(let text) = trial.listGoodsForSale(good: entry.good, quantity: 1, unitPrice: band.referencePrice, countryCode: entry.country) { block = text }
            return MarketSellableGood(good: entry.good, name: info.name, unitName: info.unit.marketName, countryCode: entry.country, quantity: free,
                                      unitCost: entry.quantity > 0 ? CentRounding.cents(entry.cost / entry.quantity) : 0, band: band, block: block)
        }.sorted { ($0.name, $0.countryCode) < ($1.name, $1.countryCode) }
    }

    func marketOwnedMachines() -> [MarketOwnedMachine] {
        let catalog = MarketCatalog(state: state, data: data)
        let today = state.marketToday
        let market = state.marketWorld.market
        let records = state.holdings.held(by: state.playerOwner, kind: .equipment) + state.holdings.held(by: state.playerOwner, kind: .vehicle)
        return records.compactMap { record -> MarketOwnedMachine? in
            guard let key = state.marketMachineKey(record.ref) else { return nil }
            let arrival = record.detail[MarketHoldingDetail.arrival]?.int ?? 0
            let machineState: MarketMachineState
            if arrival > today {
                machineState = .inTransit(daysLeft: arrival - today)
            } else if let businessID = record.usedBy {
                machineState = .working(companyID: businessID, companyName: state.company(businessID)?.name ?? "A business")
            } else {
                machineState = .idle
            }
            guard MarketMachineRule.isOffered(state: machineState, isListed: market.isListed(record.ref)) else { return nil }
            let age = state.marketAgeYears(record.ref)
            let band = marketReference(machineModel: key.rawValue, ageYears: age, countryCode: state.homeCountryCode)
            var block: String?
            if let band {
                var trial = self
                if case .refused(let text) = trial.listMachineForSale(asset: record.ref, unitPrice: band.referencePrice) { block = text }
            }
            return MarketOwnedMachine(ref: record.ref, name: catalog.modelName(key.rawValue), isVehicle: record.ref.kind == .vehicle, ageYears: age, state: machineState,
                                      band: band, block: block, attachTargets: marketAttachTargets(modelKey: key.rawValue, isVehicle: record.ref.kind == .vehicle))
        }.sorted { ($0.stateOrder, $0.name, $0.id) < ($1.stateOrder, $1.name, $1.id) }
    }

    func marketWorkingMachines() -> MarketWorkingMachines {
        let today = state.marketToday
        let records = state.holdings.held(by: state.playerOwner, kind: .equipment) + state.holdings.held(by: state.playerOwner, kind: .vehicle)
        var result = MarketWorkingMachines(count: 0, companyIDs: [], companyNames: [])
        for record in records.sorted(by: { $0.ref.id < $1.ref.id }) {
            guard state.marketMachineKey(record.ref) != nil, (record.detail[MarketHoldingDetail.arrival]?.int ?? 0) <= today, let businessID = record.usedBy,
                  let company = state.company(businessID) else { continue }
            result.count += 1
            if !result.companyIDs.contains(businessID) {
                result.companyIDs.append(businessID)
                result.companyNames.append(company.name)
            }
        }
        return result
    }

    func spareMachines(forCompany companyID: Int) -> [MarketOwnedMachine] {
        marketOwnedMachines().filter { $0.state == .idle && $0.attachTargets.contains { $0.id == companyID } }
    }

    func marketSellableProperties() -> [MarketSellableProperty] {
        let records = (state.holdings.held(by: state.playerOwner, kind: .building) + state.holdings.held(by: state.playerOwner, kind: .plot)).sorted { $0.ref.id < $1.ref.id }
        return records.compactMap { record -> MarketSellableProperty? in
            guard let sale = marketReference(asset: record.ref) else { return nil }
            let country = state.marketCountry(of: record.ref)
            let isPlot = record.ref.kind == .plot
            let saleBand = state.referenceBand(.kind(isPlot ? .plot : .buildingForSale), countryCode: country, base: sale.referencePrice, ageYears: 0)
            var trial = self
            var saleBlock: String?
            let saleTry = isPlot ? trial.listPlotForSale(plot: record.ref, price: saleBand.referencePrice) : trial.listBuildingForSale(building: record.ref, price: saleBand.referencePrice)
            if case .refused(let text) = saleTry { saleBlock = text }
            return MarketSellableProperty(ref: record.ref, title: state.marketPropertyTitle(record), countryCode: country, usage: marketUsageText(record), saleBand: saleBand, saleBlock: saleBlock)
        }
    }

    func marketSellableBusinesses() -> [MarketSellableBusiness] {
        let catalog = MarketCatalog(state: state, data: data)
        return state.companies.filter { $0.status.isLive }.map { company in
            let bundle = state.businessBundle(company.id)
            let loans = state.loans(onAssetsOf: company.id)
            let base = state.marketBusinessValue(bundle, catalog: catalog, countryCode: company.countryCode)
            let band = state.referenceBand(.kind(.wholeBusiness), countryCode: company.countryCode, base: base, ageYears: 0)
            var trial = self
            var block: String?
            if case .refused(let text) = trial.listBusinessForSale(companyID: company.id, price: band.referencePrice) { block = text }
            return MarketSellableBusiness(companyID: company.id, name: company.name, countryCode: company.countryCode, buildingCount: bundle.buildings.count + bundle.leaseIDs.count,
                                          machineCount: bundle.equipment.count, staffCount: bundle.staffContracts.count, loanCount: loans.count,
                                          loanBalance: loans.reduce(0) { $0 + $1.balance }, band: band, block: block,
                                          largestShare: CompanySale.largestShareSold(state, companyID: company.id),
                                          shareBlock: state.businessShareProblem(companyID: company.id, percent: CompanySale.smallestShareSold))
        }
    }

    func marketAttachTargets(modelKey: String, isVehicle: Bool) -> [MarketAttachTarget] {
        let parts = modelKey.split(separator: ".", maxSplits: 2).map(String.init)
        return state.companies.filter { company in
            guard company.status.isLive, company.status != .closed else { return false }
            return isVehicle || (parts.count == 3 && parts[1] == company.type)
        }.map { MarketAttachTarget(id: $0.id, name: $0.name) }
    }

    func marketUsageText(_ record: HoldingRecord) -> String {
        if let space = state.companySpace(record.ref) { return (state.company(space.companyID)?.name ?? "A business") + ": " + space.unitsText + " empty" }
        if let businessID = record.usedBy { return "Used by " + (state.company(businessID)?.name ?? "a business") }
        if state.lease(on: record.ref) != nil { return "Let out" }
        return "Empty"
    }
}

extension MarketOwnedMachine {
    var stateOrder: Int {
        switch state {
        case .idle: return 0
        case .inTransit: return 1
        case .working: return 2
        }
    }
}
