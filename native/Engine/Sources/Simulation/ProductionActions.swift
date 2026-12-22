import Foundation
import GameCore
import Finance
import Property
import Production

extension BuildRules {
    func startProductionLine(_ s: inout GameState, buildingRef: AssetRef, recipeID: String) -> Result<Int, BuildRefusal> {
        guard let building = s.building(buildingRef) else { return .failure(.buildingNotOwned) }
        guard [.factory, .farm].contains(building.kind) else { return .failure(.notAProductionBuilding) }
        guard s.businessUsing(buildingRef) != nil else { return .failure(.needsBusiness) }
        guard let recipe = production.recipe(recipeID), !recipe.isExternal else { return .failure(.unknownRecipe) }
        guard !recipe.isExtraction || building.kind == .farm else { return .failure(.notAllowedHere) }
        let id = s.makeID()
        s.productionLines += [ProductionLineRecord(id: id, building: buildingRef.id, recipeID: recipeID, lastBatches: 0, lastLimit: .noMachines, workerCount: 0)]
        return .success(id)
    }

    func buyProductionMachine(_ s: inout GameState, lineID: Int, kind: ProductionMachineKind, count: Int) -> Result<[AssetRef], BuildRefusal> {
        guard let line = s.productionLine(lineID) else { return .failure(.lineNotFound) }
        guard let spec = production.machineSpec(kind) else { return .failure(.unknownMachine) }
        let total = spec.purchasePrice * Double(max(count, 0))
        guard count > 0, s.cash >= total else { return .failure(.notEnoughCash) }
        Payments.playerPays(&s, total, label: "Production machine")
        let refs = (0..<count).map { _ in s.addMachine(kind: kind, lineID: lineID, buildingID: line.building, value: spec.purchasePrice) }
        return .success(refs)
    }

    func assignProductionWorker(_ s: inout GameState, lineID: Int, personID: Int, assigned: Bool) -> Result<Void, BuildRefusal> {
        guard let line = s.productionLine(lineID) else { return .failure(.lineNotFound) }
        guard let business = s.businessUsing(line.buildingRef), s.assignWorker(personID: personID, business: business, lineID: assigned ? lineID : nil) else { return .failure(.workerNotFound) }
        return .success(())
    }

    func buyStockFromTown(_ s: inout GameState, good: GoodID, quantity: Double, buildingRef: AssetRef?) -> Result<Double, BuildRefusal> {
        guard let info = production.good(good), quantity > 0 else { return .failure(.unknownGood) }
        var warehouse: Warehouse
        if let buildingRef {
            guard let building = s.storageBuilding(buildingRef) else { return .failure(.notAStorageBuilding) }
            warehouse = s.warehouse(of: building, tuning: property)
        } else {
            guard info.construction else { return .failure(.notAStorageBuilding) }
            warehouse = s.yardWarehouse()
        }
        let added = warehouse.adding(StockMovement(good: good, quantity: quantity, unitCost: info.basePrice), week: s.week, catalogue: production)
        guard added.rejected < 0.000001 else { return .failure(.notEnoughRoom) }
        let cost = quantity * info.basePrice
        guard s.cash >= cost else { return .failure(.notEnoughCash) }
        Payments.playerPays(&s, cost, label: "Goods from the town")
        s.store(added.warehouse)
        return .success(cost)
    }

    func sellLeftoversToTown(_ s: inout GameState, buildingRef: AssetRef, good: GoodID, quantity: Double?) -> Result<Double, BuildRefusal> {
        guard let building = s.storageBuilding(buildingRef) else { return .failure(.notAStorageBuilding) }
        guard production.good(good) != nil else { return .failure(.unknownGood) }
        let warehouse = s.warehouse(of: building, tuning: property)
        guard warehouse.quantity(of: good) > 0.000001 else { return .failure(.notEnoughStock) }
        let sale = quantity.map { TownWholesale.buyLeftovers(good: good, quantity: $0, from: warehouse, catalogue: production) } ?? TownWholesale.buyAllLeftovers(good: good, from: warehouse, catalogue: production)
        s.store(sale.warehouse)
        Payments.playerReceives(&s, sale.revenue, label: "Leftovers sold to the town")
        s.books.add("rev", sale.revenue)
        s.books.add("cogs", sale.costOfGoods)
        return .success(sale.revenue)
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
    mutating func buyStockFromTown(good: GoodID, quantity: Double, building: AssetRef? = nil) -> Result<Double, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Double, BuildRefusal> = .failure(.notAStorageBuilding)
        update { s, _, _ in result = rules.buyStockFromTown(&s, good: good, quantity: quantity, buildingRef: building) }
        return result
    }

    @discardableResult
    mutating func sellLeftoversToTown(building: AssetRef, good: GoodID, quantity: Double? = nil) -> Result<Double, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Double, BuildRefusal> = .failure(.notAStorageBuilding)
        update { s, _, _ in result = rules.sellLeftoversToTown(&s, buildingRef: building, good: good, quantity: quantity) }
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
