import Foundation
import GameCore
import Property

public struct BuildProjectRecord: Codable, Equatable, Sendable, Identifiable {
    public var project: ConstructionProject
    public var crewIDs: [Int]
    public var quotedPriceIndex: Double?

    public var id: Int { project.id }
}

extension GameState {
    public var buildProjects: [BuildProjectRecord] {
        get { (rest[StateKey.buildProjects] ?? .null).decoded(as: [BuildProjectRecord].self) ?? [] }
        set { rest[StateKey.buildProjects] = newValue.isEmpty ? nil : JSONValue(encoding: newValue) }
    }

    public func buildProject(_ id: Int) -> BuildProjectRecord? {
        buildProjects.first { $0.id == id }
    }

    func buildProject(onPlot plot: Plot) -> BuildProjectRecord? {
        buildProjects.first { $0.project.scope.isNewBuilding && $0.project.plot.id == plot.id }
    }

    func buildProject(upgrading buildingID: Int) -> BuildProjectRecord? {
        buildProjects.first { $0.project.targetBuildingID == buildingID }
    }

    mutating func save(_ record: BuildProjectRecord) {
        var all = buildProjects
        if let i = all.firstIndex(where: { $0.id == record.id }) { all[i] = record } else { all.append(record) }
        buildProjects = all
    }

    mutating func removeBuildProject(_ id: Int) {
        buildProjects = buildProjects.filter { $0.id != id }
    }

    func crewIDsInUse(except projectID: Int? = nil) -> Set<Int> {
        Set(buildProjects.filter { $0.id != projectID }.flatMap(\.crewIDs))
    }
}
