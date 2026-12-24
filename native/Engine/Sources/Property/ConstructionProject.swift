import GameCore

public enum ConstructionState: String, Codable, Sendable, CaseIterable {
    case planned, waitingForPermit, waitingForMaterials, building, done
}

public enum ConstructionMode: String, Codable, Sendable {
    case selfManaged, projectManager
}

public struct ConstructionProject: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var owner: OwnerRef
    public var plot: Plot
    public var kind: BuildingKind
    public var scope: ConstructionScope
    public var luxury: Int
    public var mode: ConstructionMode
    public var state: ConstructionState
    public var plan: ConstructionPlan
    public var permitWeeksLeft: Int
    public var delivered: [GoodID: Int]
    public var crewAssigned: Int
    public var progress: Double
    public var delayedWeeks: Int
    public var targetBuildingID: Int?
    public var managerFeeShare: Double
    public var contractID: Int?

    public init(id: Int, owner: OwnerRef, plot: Plot, kind: BuildingKind, scope: ConstructionScope, luxury: Int, mode: ConstructionMode, targetBuildingID: Int? = nil, existingFloors: Int = 0, tuning: PropertyTuning = .bundled) {
        self.id = id
        self.owner = owner
        self.plot = plot
        self.kind = kind
        self.scope = scope
        self.luxury = min(max(luxury, 1), 3)
        self.mode = mode
        self.state = .planned
        self.plan = ConstructionPlanner.plan(kind: kind, scope: scope, luxury: self.luxury, country: plot.country, existingFloors: existingFloors, tuning: tuning)
        self.permitWeeksLeft = 0
        self.delivered = [:]
        self.crewAssigned = 0
        self.progress = 0
        self.delayedWeeks = 0
        self.targetBuildingID = targetBuildingID
        self.managerFeeShare = tuning.projectManager.feeShare
    }

    public var isContracted: Bool { contractID != nil }

    public var projectManagerFee: Double { mode == .projectManager ? plan.buildCost * managerFeeShare : 0 }

    public func missingMaterials(upTo share: Double = 1) -> [GoodID: Int] {
        var missing: [GoodID: Int] = [:]
        for (good, needed) in plan.materials {
            let wanted = Int((Double(needed) * min(share, 1)).rounded(.up))
            let gap = wanted - (delivered[good] ?? 0)
            if gap > 0 { missing[good] = gap }
        }
        return missing
    }

    public var materialsShare: Double {
        let shares = plan.materials.map { Double(delivered[$0.key] ?? 0) / Double($0.value) }
        return min(shares.min() ?? 1, 1)
    }
}
