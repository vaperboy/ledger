import Foundation
import GameCore
import Finance
import Businesses
import Property
import Production

extension BuildRules {
    func startProductionLine(_ s: inout GameState, buildingRef: AssetRef, recipeID: String) -> Result<Int, BuildRefusal> {
        let site = s.productionSite(buildingRef)
        if site == nil {
            guard s.building(buildingRef) != nil else { return .failure(.buildingNotOwned) }
            return .failure(.notAProductionBuilding)
        }
        guard let business = s.businessUsing(buildingRef) else { return .failure(.needsBusiness) }
        guard let recipe = production.recipe(recipeID), !recipe.isExternal else { return .failure(.unknownRecipe) }
        guard !recipe.isExtraction || site?.isFarm == true else { return .failure(.notAllowedHere) }
        let id = s.makeID()
        let live = Set(s.productionLines.map(\.id))
        let spare = s.holdings.held(by: s.playerOwner, kind: .equipment).filter {
            $0.detail[ProductionMachineDetail.kind]?.string == recipe.machine.rawValue && !live.contains($0.detail[ProductionMachineDetail.line]?.int ?? 0)
        }
        s.productionLines += [ProductionLineRecord(id: id, building: buildingRef.id, recipeID: recipeID, company: business)]
        for machine in spare.prefix(1) {
            s.setBuildingDetail(machine.ref, ProductionMachineDetail.line, .number(Double(id)))
            s.setBuildingDetail(machine.ref, ProductionMachineDetail.building, .number(Double(buildingRef.id)))
        }
        if FarmFactory.handles(s.company(business)?.type ?? "") {
            for output in recipe.outputs { GoodsMarket.setAutoSell(&s, output.good, on: true) }
        }
        return .success(id)
    }

    func buyProductionMachine(_ s: inout GameState, lineID: Int, kind: ProductionMachineKind, count: Int) -> Result<[AssetRef], BuildRefusal> {
        guard let line = s.productionLine(lineID) else { return .failure(.lineNotFound) }
        guard let spec = production.machineSpec(kind) else { return .failure(.unknownMachine) }
        let country = s.storageCountry(line.buildingRef) ?? s.homeCountryCode
        let price = machinePrice(spec, in: country, state: s)
        let total = price * Double(max(count, 0))
        guard count > 0, s.cash >= total else { return .failure(.notEnoughCash) }
        Payments.playerPays(&s, total, label: "Production machine")
        let refs = (0..<count).map { _ in s.addMachine(kind: kind, lineID: lineID, buildingID: line.building, value: price) }
        GoodsMarket.bought(&s, GoodID(rawValue: ItemMarket.modelKey(kind.marketModel)), country, units: Double(count))
        return .success(refs)
    }

    func machinePrice(_ spec: ProductionMachineSpec, in country: String, state s: GameState) -> Double {
        ItemMarket.newPrice(s, model: spec.kind.marketModel, countryCode: country, catalogue: spec.purchasePrice)
    }

    func assignProductionWorker(_ s: inout GameState, lineID: Int, personID: Int, assigned: Bool) -> Result<Void, BuildRefusal> {
        guard let line = s.productionLine(lineID) else { return .failure(.lineNotFound) }
        guard let business = s.businessUsing(line.buildingRef), s.assignWorker(personID: personID, business: business, lineID: assigned ? lineID : nil) else { return .failure(.workerNotFound) }
        return .success(())
    }

    func moveStock(_ s: inout GameState, good: GoodID, quantity: Double, from sourceRef: AssetRef, to targetRef: AssetRef) -> Result<Void, BuildRefusal> {
        guard let source = s.storageBuilding(sourceRef), let target = s.storageBuilding(targetRef), sourceRef != targetRef else { return .failure(.notAStorageBuilding) }
        guard let info = production.good(good), quantity > 0 else { return .failure(.unknownGood) }
        var from = s.warehouse(of: source, tuning: property)
        var to = s.warehouse(of: target, tuning: property)
        guard from.quantity(of: good) + 0.000001 >= quantity else { return .failure(.notEnoughStock) }
        guard to.freeSpace(production) + 0.000001 >= quantity * info.volume else { return .failure(.notEnoughRoom) }
        var remaining = quantity
        for lot in from.lots.filter({ $0.good == good }).sorted(by: { ($0.receivedWeek, $0.id) < ($1.receivedWeek, $1.id) }) where remaining > 0.000001 {
            let moved = min(lot.quantity, remaining)
            remaining -= moved
            if let i = from.lots.firstIndex(where: { $0.id == lot.id }) {
                from.lots[i].quantity -= moved
                if from.lots[i].quantity <= 0.000001 { from.lots.remove(at: i) }
            }
            to.lots.append(StockLot(id: to.nextLotID, good: good, quantity: moved, unitCost: lot.unitCost, owner: lot.owner, receivedWeek: lot.receivedWeek,
                                    countryCode: target.plot.country, businessID: lot.businessID))
            to.nextLotID += 1
        }
        s.store(from)
        s.store(to)
        return .success(())
    }
}

public extension GameEngine {
    @discardableResult
    mutating func setUpProductionLines(companyID: Int) -> Result<Void, BuildRefusal> {
        var result: Result<Void, BuildRefusal> = .failure(.notAProductionBuilding)
        update { s, _, _ in
            guard !s.productionSites(ofBusiness: companyID).isEmpty else { return }
            result = FarmFactory.setUpLines(&s, companyID: companyID) ? .success(()) : .failure(.notEnoughCash)
        }
        return result
    }

    func productionSites(companyID: Int) -> [BuildBuildingRead] {
        let rules = BuildRules(state: state, data: data)
        return state.productionSites(ofBusiness: companyID).compactMap { site in buildBuilding(site.ref.id) ?? rules.siteRead(site, state: state, data: data) }
    }

    @discardableResult
    mutating func startProductionLine(building: AssetRef, recipeID: String) -> Result<Int, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Int, BuildRefusal> = .failure(.buildingNotOwned)
        update { s, _, _ in result = rules.startProductionLine(&s, buildingRef: building, recipeID: recipeID) }
        return result
    }

    @discardableResult
    mutating func buyProductionMachine(line: Int, kind: ProductionMachineKind, count: Int = 1) -> Result<[AssetRef], BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        return holdingBigPurchaseDuringGrace(refused: .failure(.graceHold)) { engine in
            var result: Result<[AssetRef], BuildRefusal> = .failure(.lineNotFound)
            engine.update { s, _, _ in result = rules.buyProductionMachine(&s, lineID: line, kind: kind, count: count) }
            return result
        }
    }

    @discardableResult
    mutating func assignProductionWorker(line: Int, personID: Int, assigned: Bool = true) -> Result<Void, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Void, BuildRefusal> = .failure(.lineNotFound)
        update { s, _, _ in result = rules.assignProductionWorker(&s, lineID: line, personID: personID, assigned: assigned) }
        return result
    }

    @discardableResult
    mutating func moveStock(good: GoodID, quantity: Double, from: AssetRef, to: AssetRef) -> Result<Void, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Void, BuildRefusal> = .failure(.notAStorageBuilding)
        update { s, _, _ in result = rules.moveStock(&s, good: good, quantity: quantity, from: from, to: to) }
        return result
    }
}

extension ProductionMachineKind {
    var marketModel: String { "mach.\(rawValue)" }
}

extension ProductionCatalogue {
    static let machineModels: [String] = ((try? ProductionCatalogue.bundled())?.machines ?? []).map(\.kind.marketModel)
}
