import Foundation
import GameCore
import Property

enum PlotDetail {
    static let plot = "pl"
    static let intendedKind = "pf"
    static let value = BuildingDetail.value
}

extension GameState {
    public func plot(_ ref: AssetRef) -> Plot? {
        guard ref.kind == .plot, let record = holdings.record(ref), record.owner == playerOwner else { return nil }
        return plot(record)
    }

    func plot(_ record: HoldingRecord) -> Plot? {
        record.detail[PlotDetail.plot]?.decoded(as: Plot.self)
    }

    func intendedKind(ofPlot ref: AssetRef) -> BuildingKind? {
        holdings.record(ref)?.detail[PlotDetail.intendedKind].flatMap { BuildingKind(rawValue: $0.string) }
    }

    public func plotsOwned() -> [Plot] {
        holdings.held(by: playerOwner, kind: .plot).compactMap { plot($0) }.sorted { $0.id < $1.id }
    }

    mutating func addPlot(_ plot: Plot, intendedKind: BuildingKind, value: Double) {
        let ref = plot.assetRef
        let detail: [String: JSONValue] = [PlotDetail.plot: JSONValue(encoding: plot), PlotDetail.intendedKind: .string(intendedKind.rawValue), PlotDetail.value: .number(value)]
        try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, detail: detail))
    }

    mutating func setPlotValue(_ ref: AssetRef, _ value: Double) {
        setBuildingDetail(ref, PlotDetail.value, .number(value))
    }

    mutating func removePlot(_ ref: AssetRef) {
        _ = try? holdings.remove(ref)
    }
}
