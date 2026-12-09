import GameCore

public struct ProductionLine: Codable, Sendable, Equatable {
    public var id: Int
    public var building: AssetRef
    public var machines: [ProductionMachine]
    public var workers: [ProductionWorker]
    public var recipeID: String?

    public init(id: Int, building: AssetRef, machines: [ProductionMachine] = [], workers: [ProductionWorker] = [], recipeID: String? = nil) {
        self.id = id
        self.building = building
        self.machines = machines
        self.workers = workers
        self.recipeID = recipeID
    }

    public func workingMachines(of kind: ProductionMachineKind) -> [ProductionMachine] {
        machines.filter { $0.kind == kind && $0.isWorking }
    }

    public func choosing(recipe: ProductionRecipe) -> ProductionLine {
        var next = self
        next.recipeID = recipe.id
        return next
    }

    public func assigning(_ worker: ProductionWorker) -> ProductionLine {
        guard !workers.contains(where: { $0.id == worker.id }) else { return self }
        var next = self
        next.workers.append(worker)
        return next
    }

    public func releasing(workerID: Int) -> ProductionLine {
        var next = self
        next.workers.removeAll { $0.id == workerID }
        return next
    }

    public func adding(_ machine: ProductionMachine) -> ProductionLine {
        var next = self
        next.machines.append(machine)
        return next
    }

    public func removing(machineID: Int) -> ProductionLine {
        var next = self
        next.machines.removeAll { $0.id == machineID }
        return next
    }
}
