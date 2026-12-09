import Foundation
import GameCore

public struct ProductionCatalogue: Codable, Sendable {
    public var goods: [ProductionGood]
    public var recipes: [ProductionRecipe]
    public var machines: [ProductionMachineSpec]
    public var machineHoursPerWeek: Double
    public var workerHoursPerWeek: Double
    public var wagePerHour: Double

    public func good(_ id: GoodID) -> ProductionGood? { goods.first { $0.id == id } }
    public func recipe(_ id: String) -> ProductionRecipe? { recipes.first { $0.id == id } }
    public func machineSpec(_ kind: ProductionMachineKind) -> ProductionMachineSpec? { machines.first { $0.kind == kind } }
    public func recipes(producing good: GoodID) -> [ProductionRecipe] { recipes.filter { $0.outputs.contains { $0.good == good } } }
    public func recipes(onMachine kind: ProductionMachineKind) -> [ProductionRecipe] { recipes.filter { $0.machine == kind } }
    public func chain(_ name: String) -> [ProductionRecipe] { recipes.filter { $0.chain == name }.sorted { $0.step < $1.step } }
    public var chainNames: [String] { Array(Set(recipes.map(\.chain))).sorted() }
    public var constructionGoods: [ProductionGood] { goods.filter(\.construction) }

    public static func bundled() throws -> ProductionCatalogue {
        guard let url = Bundle.module.url(forResource: "production", withExtension: "json", subdirectory: "Resources") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(ProductionCatalogue.self, from: Data(contentsOf: url))
    }
}
