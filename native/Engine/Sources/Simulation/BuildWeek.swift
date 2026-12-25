import Foundation
import GameCore
import Businesses

enum BuildWeek {
    static func hasWork(_ s: GameState) -> Bool {
        !s.holdings.held(by: s.playerOwner, kind: .plot).isEmpty || !s.holdings.held(by: s.playerOwner, kind: .building).isEmpty
            || !s.productionLines.isEmpty || !s.buildProjects.isEmpty || !s.builderCrew().isEmpty || !s.districts.isEmpty
    }

    static func run(_ s: inout GameState, data: GameData) {
        guard hasWork(s) else { return }
        let rules = BuildRules(state: s, data: data)
        rules.payCrew(&s)
        rules.runProjects(&s)
        rules.runBuildings(&s, data: data)
        BuildingFloorWeek.weekly(&s, data: data)
        rules.runDistricts(&s)
        rules.refreshBuildingValues(&s)
        rules.runProduction(&s, data: data)
        s.settleForwardSales(data: data)
        GroupChain.deliver(&s, data: data)
        rules.runSpoilage(&s)
        s.runAutoSell(data: data)
        rules.refreshPlotValues(&s)
    }

    static func monthly(_ s: inout GameState, data: GameData) {
        guard !s.holdings.held(by: s.playerOwner, kind: .building).isEmpty else { return }
        BuildRules(state: s, data: data).runBuildingsMonthly(&s)
        BuildingFloorWeek.monthly(&s, data: data)
    }
}
