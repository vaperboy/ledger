import GameCore
import Finance
import Property
import Simulation

struct PlotChoiceRead: Equatable, Sendable, Identifiable {
    var kind: BuildingKind
    var floorsLow: Int
    var floorsHigh: Int
    var id: BuildingKind { kind }
}

struct PlotTrial {
    var engine: GameEngine
    var ref: AssetRef

    static func make(_ e: GameEngine, city: String, district: String, kind: BuildingKind) -> PlotTrial? {
        var trial: GameEngine = e
        trial.update { state, _, _ in Payments.playerReceives(&state, 1e12, label: "Preview") }
        guard case .success(let ref) = trial.buyPlot(cityID: city, district: district, intendedKind: kind) else { return nil }
        return PlotTrial(engine: trial, ref: ref)
    }

    static func choices(_ e: GameEngine, plot: AssetRef) -> [PlotChoiceRead] {
        e.buildKinds(forPlot: plot)
            .filter { (k: BuildKindRead) -> Bool in k.fitsPlot && k.allowedOnPlot }
            .map { (k: BuildKindRead) -> PlotChoiceRead in PlotChoiceRead(kind: k.kind, floorsLow: k.floorsMin, floorsHigh: k.floorsMax) }
    }
}
