import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct StarterTrade: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var startUpCost: Double?
}

public extension GameEngine {
    static let starterTradeIDs: [String] = TradeUnlocks.starterIDs

    static func countriesBySize() -> [Country] {
        let all: [Country] = (try? CountryBook.bundled().countries) ?? []
        return all.sorted { (a: Country, b: Country) -> Bool in
            a.populationMillions != b.populationMillions ? a.populationMillions > b.populationMillions : a.name < b.name
        }
    }

    static func startableTrades(countryCode: String) -> [StarterTrade] {
        guard let preview = try? GameEngine.newGame(countryCode: countryCode, playerName: "Preview", seed: 1) else { return [] }
        let rows: [TradePickerRow] = preview.tradePickerRows()
        var costs: [String: Double] = [:]
        for r in rows where r.blocked == nil { if let c = r.startUpCost { costs[r.tradeID] = c } }
        var out: [StarterTrade] = []
        for id in starterTradeIDs {
            guard let bd = preview.data.catalog[id], SpecialFamilies.isStartable(bd), let cost = costs[id] else { continue }
            out.append(StarterTrade(id: id, name: bd.name, startUpCost: cost))
        }
        return out.sorted { ($0.startUpCost ?? 0) < ($1.startUpCost ?? 0) }
    }
}
