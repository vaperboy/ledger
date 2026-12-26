import GameCore

public struct ProductionCapacity: Sendable, Equatable {
    public var batches: Int
    public var limit: ProductionLimit
    public var byMachines: Int
    public var byWorkers: Int
    public var byInputs: Int
    public var byStorage: Int

    public static func assess(line: ProductionLine, recipe: ProductionRecipe, warehouse: Warehouse, catalogue: ProductionCatalogue, season: ProductionSeason, wanted: Int = .max, machineHoursFactor: Double = 1, carry: Double? = nil) -> ProductionCapacity {
        let machineCount = line.workingMachines(of: recipe.machine).count
        let machineHours = Double(machineCount) * catalogue.machineHoursPerWeek * machineHoursFactor
        let byMachines = Int(saturating: (machineHours / recipe.hoursPerBatch).rounded(.down))
        let workerHours = Double(line.workers.count) * catalogue.workerHoursPerWeek
        let part = carry.flatMap { done in partCrew(line: line, recipe: recipe, catalogue: catalogue).map { done + $0 } }
        let byWorkers = part.map { Int(saturating: ($0 + 0.000001).rounded(.down)) } ?? (line.workers.count < recipe.workers ? 0 : recipe.workers > 0 ? Int((workerHours / (Double(recipe.workers) * recipe.hoursPerBatch)).rounded(.down)) : Int.max)
        let byInputs = recipe.inputs.map { Int(saturating: (warehouse.quantity(of: $0.good) / $0.quantity).rounded(.down)) }.min() ?? Int.max
        let byStorage = storageBatches(recipe: recipe, warehouse: warehouse, catalogue: catalogue, season: season)
        let ranked: [(Int, ProductionLimit)] = [(byMachines, .machines), (byWorkers, .workers), (byInputs, .inputs), (byStorage, .storage), (wanted, .demand)]
        let tightest = ranked.min { $0.0 < $1.0 } ?? (0, .machines)
        let batches = max(0, tightest.0)
        let limit: ProductionLimit
        if batches == 0 {
            limit = machineCount == 0 ? .noMachines : (byWorkers == 0 ? (part == nil ? .noWorkers : .workers) : (wanted == 0 ? .demand : (byInputs == 0 ? .noInputs : .noStorage)))
        } else {
            limit = tightest.1
        }
        return ProductionCapacity(batches: batches, limit: limit, byMachines: byMachines, byWorkers: byWorkers, byInputs: byInputs, byStorage: byStorage)
    }

    public static func partCrew(line: ProductionLine, recipe: ProductionRecipe, catalogue: ProductionCatalogue) -> Double? {
        guard !line.workers.isEmpty, line.workers.count < recipe.workers, recipe.hoursPerBatch > 0 else { return nil }
        return Double(line.workers.count) * catalogue.workerHoursPerWeek / (Double(recipe.workers) * recipe.hoursPerBatch)
    }

    private static func storageBatches(recipe: ProductionRecipe, warehouse: Warehouse, catalogue: ProductionCatalogue, season: ProductionSeason) -> Int {
        let factor = recipe.yieldFactor(in: season)
        let outVolume = recipe.outputs.reduce(0) { $0 + $1.quantity * factor * (catalogue.good($1.good)?.volume ?? 1) }
        let inVolume = recipe.inputs.reduce(0) { $0 + $1.quantity * (catalogue.good($1.good)?.volume ?? 1) }
        let growth = outVolume - inVolume
        guard growth > 0 else { return Int.max }
        return Int(saturating: (warehouse.freeSpace(catalogue) / growth).rounded(.down))
    }
}
