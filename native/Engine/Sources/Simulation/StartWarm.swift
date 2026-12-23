import Foundation
import GameCore

public enum StartWarm {
    public static let most = 12
    public static let wanted = 3

    public static func key(week: Int, tradeID: String, cityID: String) -> String { "\(tradeID)|\(cityID)|\(week)" }

    public static func isSettled(_ done: [StartEstimate]) -> Bool { StartEstimate.suggestions(done, limit: wanted).count >= wanted }

    public static func suggested(_ done: [StartEstimate]) -> [String] {
        guard done.count >= wanted else { return [] }
        return StartEstimate.suggestions(done, limit: wanted).map { $0.facts.tradeID }
    }

    public static func visible(_ done: [StartEstimate], chosen: String, finished: Bool) -> String {
        let ordered = done.sorted { $0.facts.tradeID < $1.facts.tradeID }
        let own = ordered.first { $0.facts.tradeID == chosen }
        let ownFigures = own.map { "\($0.paybackLow ?? -1),\($0.paybackHigh ?? -1),\($0.someNeverPayBack)" } ?? "-"
        return "\(suggested(ordered).joined(separator: ","))|\(chosen):\(ownFigures)|\(finished)"
    }
}

public struct StartTrialDesk: @unchecked Sendable {
    let engine: GameEngine

    public init(_ engine: GameEngine) { self.engine = engine }

    public func queue(cityID: String, chosen: String) -> [String] {
        let rows = engine.startableRows(cityID: cityID).filter { $0.isFunded }
        func rents(_ tradeID: String) -> Bool {
            let kind = engine.data.catalog[tradeID]?.premisesKind
            return !(kind == nil || kind == "none" || kind == "home")
        }
        let likely = rows.enumerated().sorted { a, b in
            let ar = rents(a.element.tradeID), br = rents(b.element.tradeID)
            return ar == br ? a.offset < b.offset : !ar
        }.map { $0.element.tradeID }
        let first = likely.contains(chosen) ? [chosen] : []
        return Array((first + likely.filter { $0 != chosen }).prefix(StartWarm.most))
    }

    public func estimate(tradeID: String, cityID: String) -> StartEstimate? {
        guard let facts = engine.startFacts(tradeID: tradeID, cityID: cityID) else { return nil }
        return StartEstimate(facts: facts, runs: engine.startJob(facts).run())
    }
}
