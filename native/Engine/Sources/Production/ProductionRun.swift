import GameCore

public struct ProductionRunResult: Sendable, Equatable {
    public var line: ProductionLine
    public var warehouse: Warehouse
    public var effects: ProductionEffects
    public var batches: Int
    public var limit: ProductionLimit
    public var carry: Double = 0
}

public enum ProductionRun {
    public static func week(line: ProductionLine, warehouse: Warehouse, week: Int, catalogue: ProductionCatalogue, wanted: Int = .max,
                            machineHoursFactor: Double = 1, yieldBoost: Double = 1, extraWear: Double = 0, yields: [GoodID: Double] = [:], carry: Double? = nil) -> ProductionRunResult {
        guard let recipeID = line.recipeID, let recipe = catalogue.recipe(recipeID) else {
            return idle(line, warehouse, .noRecipe, [.noRecipeChosen])
        }
        let season = ProductionSeason(week: week)
        let capacity = ProductionCapacity.assess(line: line, recipe: recipe, warehouse: warehouse, catalogue: catalogue, season: season, wanted: wanted, machineHoursFactor: machineHoursFactor, carry: carry)
        let work = carry.flatMap { done in ProductionCapacity.partCrew(line: line, recipe: recipe, catalogue: catalogue).map { done + $0 } } ?? 0
        guard capacity.batches > 0 else {
            var waiting = idle(line, warehouse, capacity.limit, idleNotices(line, recipe, warehouse, capacity, catalogue))
            waiting.carry = min(1, work)
            return waiting
        }
        var result = execute(line: line, recipe: recipe, warehouse: warehouse, week: week, catalogue: catalogue, season: season, capacity: capacity, yieldBoost: yieldBoost, extraWear: extraWear, yields: yields)
        result.carry = min(1, max(0, work - Double(capacity.batches)))
        return result
    }

    private static func idle(_ line: ProductionLine, _ warehouse: Warehouse, _ limit: ProductionLimit, _ notices: [ProductionNotice]) -> ProductionRunResult {
        ProductionRunResult(line: line, warehouse: warehouse, effects: ProductionEffects(notices: notices), batches: 0, limit: limit)
    }

    private static func idleNotices(_ line: ProductionLine, _ recipe: ProductionRecipe, _ warehouse: Warehouse, _ capacity: ProductionCapacity, _ catalogue: ProductionCatalogue) -> [ProductionNotice] {
        switch capacity.limit {
        case .noMachines: return [.noWorkingMachine(recipe.machine)]
        case .noWorkers: return [.notEnoughWorkers(needed: recipe.workers, assigned: line.workers.count)]
        case .workers: return []
        case .noInputs: return recipe.inputs.filter { warehouse.quantity(of: $0.good) < $0.quantity }.map { .inputShortage($0.good) }
        default: return recipe.outputs.map { .storageFull($0.good) }
        }
    }

    private static func execute(line: ProductionLine, recipe: ProductionRecipe, warehouse: Warehouse, week: Int, catalogue: ProductionCatalogue, season: ProductionSeason, capacity: ProductionCapacity,
                                yieldBoost: Double, extraWear: Double, yields: [GoodID: Double]) -> ProductionRunResult {
        var effects = ProductionEffects()
        var stock = warehouse
        let batches = capacity.batches
        for input in recipe.inputs {
            let taken = StockConsumption.fifo(good: input.good, quantity: input.quantity * Double(batches), from: stock.lots)
            stock.lots = taken.lots
            effects.consumed += taken.taken
        }
        let working = line.workingMachines(of: recipe.machine)
        let spec = catalogue.machineSpec(recipe.machine)
        effects.wearCost = (spec?.wearCostPerBatch ?? 0) * Double(batches)
        effects.wagesOwed = wages(line: line, recipe: recipe, batches: batches)
        let condition = working.reduce(0) { $0 + $1.condition } / Double(max(1, working.count))
        let efficiency = 0.8 + 0.2 * condition
        let factor = recipe.yieldFactor(in: season) * efficiency * yieldBoost
        let totalCost = effects.inputCost + effects.totalWages + effects.wearCost
        let outputs = recipe.outputs.map { (output: $0, quantity: $0.quantity * Double(batches) * factor * (yields[$0.good] ?? 1)) }
        let outputWeight = outputs.reduce(0) { $0 + $1.quantity * (catalogue.good($1.output.good)?.basePrice ?? 1) }
        for entry in outputs where entry.quantity > 0 {
            let weight = entry.quantity * (catalogue.good(entry.output.good)?.basePrice ?? 1)
            let unitCost = outputWeight > 0 ? totalCost * (weight / outputWeight) / entry.quantity : 0
            let stored = stock.adding(StockMovement(good: entry.output.good, quantity: entry.quantity, unitCost: unitCost), week: week, catalogue: catalogue)
            stock = stored.warehouse
            if stored.stored > 0 { effects.produced.append(StockMovement(good: entry.output.good, quantity: stored.stored, unitCost: unitCost)) }
            if stored.rejected > 0.000001 { effects.notices.append(.storageFull(entry.output.good)) }
        }
        var next = line
        let share = Double(batches) / Double(max(1, working.count))
        let loss = (spec?.conditionLossPerBatch ?? 0) * share * (1 + extraWear)
        for index in next.machines.indices where next.machines[index].kind == recipe.machine && next.machines[index].isWorking {
            next.machines[index].condition = max(0, next.machines[index].condition - loss)
            if !next.machines[index].isWorking { effects.notices.append(.machineWornOut(machineID: next.machines[index].id)) }
        }
        if recipe.yieldFactor(in: season) < 0.5 { effects.notices.append(.outOfSeason(season)) }
        return ProductionRunResult(line: next, warehouse: stock, effects: effects, batches: batches, limit: capacity.limit)
    }

    private static func wages(line: ProductionLine, recipe: ProductionRecipe, batches: Int) -> [WageOwed] {
        guard !line.workers.isEmpty else { return [] }
        let totalHours = Double(batches * recipe.workers) * recipe.hoursPerBatch
        let hoursEach = totalHours / Double(line.workers.count)
        return line.workers.map { WageOwed(workerID: $0.id, hours: hoursEach, amount: hoursEach * $0.hourlyWage) }
    }
}
