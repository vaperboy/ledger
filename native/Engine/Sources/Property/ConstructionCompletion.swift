import GameCore

public enum ConstructionCompletion {
    public static func finish(_ project: ConstructionProject, existing: Building?, newBuildingID: Int, tuning: PropertyTuning = .bundled) -> Building? {
        guard project.state == .done else { return nil }
        let cost = project.plan.buildCost + project.projectManagerFee
        switch project.scope {
        case .newBuilding(let floors):
            return Building(id: newBuildingID, owner: project.owner, kind: project.kind, plot: project.plot, floors: floors, luxury: project.luxury, buildCost: cost, condition: tuning.condition.newBuildingCondition)
        case .addFloors(let count):
            return existing.map { upgraded($0, cost: cost) { $0.floors += count; $0.luxury = max($0.luxury, project.luxury) } }
        case .addRooms(let count):
            return existing.map { upgraded($0, cost: cost) { $0.extraRooms += count } }
        case .raiseLuxury:
            return existing.map { upgraded($0, cost: cost) { $0.luxury = project.luxury } }
        }
    }

    private static func upgraded(_ building: Building, cost: Double, change: (inout Building) -> Void) -> Building {
        var next = building
        change(&next)
        next.buildCost += cost
        return next
    }

    public static func upgradeProject(id: Int, for building: Building, scope: ConstructionScope, luxury: Int, mode: ConstructionMode, floorRange: ClosedRange<Int>? = nil, tuning: PropertyTuning = .bundled) -> ConstructionProject? {
        switch scope {
        case .newBuilding: return nil
        case .addFloors(let count):
            let range = floorRange ?? tuning.spec(for: building.kind).floorRange()
            guard count > 0, range.contains(building.floors + count) else { return nil }
        case .addRooms(let count):
            guard count > 0, [.hotel, .apartments].contains(building.kind) else { return nil }
        case .raiseLuxury:
            guard luxury > building.luxury, luxury <= 3 else { return nil }
        }
        return ConstructionProject(id: id, owner: building.owner, plot: building.plot, kind: building.kind, scope: scope, luxury: luxury, mode: mode, targetBuildingID: building.id, existingFloors: building.floors, tuning: tuning)
    }

    public static func newProject(id: Int, owner: OwnerRef, plot: Plot, kind: BuildingKind, floors: Int, luxury: Int, mode: ConstructionMode, floorRange: ClosedRange<Int>? = nil, tuning: PropertyTuning = .bundled) -> ConstructionProject? {
        guard plot.compact == true || plot.fits(kind, tuning: tuning), (floorRange ?? tuning.spec(for: kind).floorRange()).contains(floors), (1...3).contains(luxury) else { return nil }
        return ConstructionProject(id: id, owner: owner, plot: plot, kind: kind, scope: .newBuilding(floors: floors), luxury: luxury, mode: mode, tuning: tuning)
    }
}
