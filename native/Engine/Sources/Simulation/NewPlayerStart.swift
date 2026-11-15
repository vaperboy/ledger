import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct StarterTrade: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var line: String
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

    /// The trades a new player can open on day one: starters that can be opened in this country, cheapest first.
    static func startableTrades(countryCode: String) -> [StarterTrade] {
        guard let preview = try? GameEngine.newGame(countryCode: countryCode, playerName: "Preview", seed: 1) else { return [] }
        let rows: [TradePickerRow] = preview.tradePickerRows()
        var costs: [String: Double] = [:]
        for r in rows where r.blocked == nil { if let c = r.startUpCost { costs[r.tradeID] = c } }
        var out: [StarterTrade] = []
        for id in starterTradeIDs {
            guard let bd = preview.data.catalog[id], SpecialFamilies.isStartable(bd), let cost = costs[id] else { continue }
            out.append(StarterTrade(id: id, name: bd.name, line: firstSentence(bd.blurb), startUpCost: cost))
        }
        return out.sorted { ($0.startUpCost ?? 0) < ($1.startUpCost ?? 0) }
    }

    static func firstSentence(_ text: String) -> String {
        guard let r = text.range(of: ". ") else { return text }
        return String(text[..<r.lowerBound]) + "."
    }

    static func suggestedCompanyName(countryCode: String, tradeID: String) -> String {
        guard let data = try? GameData.bundled() else { return "" }
        let word: String = data.catalog[tradeID]?.name ?? "Company"
        let starts: [String] = data.countries[countryCode]?.companyNameStarts ?? []
        guard let start = starts.randomElement() else { return word }
        return start + " " + word
    }

    static func startingCash(countryCode: String, tradeID: String) -> Double? {
        guard let e = try? GameEngine.newGame(countryCode: countryCode, playerName: "Preview", seed: 1, story: .fresh, tradeID: tradeID) else { return nil }
        return e.state.rest["start"]?["cash"].double
    }

    /// What a new player starts a trade with: the money left in the account once the company is open, the bank loan that paid
    /// for the rest, and what opening really cost (fit-out, kit and fees).
    static func startingTerms(countryCode: String, tradeID: String) -> (cash: Double, loan: Double, cost: Double)? {
        guard let e = try? GameEngine.newGame(countryCode: countryCode, playerName: "Preview", seed: 1, story: .fresh, tradeID: tradeID),
              let start = e.state.rest["start"]?["cash"].double else { return nil }
        let loan: Double = e.state.rest["start"]?["loan"].double ?? 0
        let left: Double = e.state.cash
        return (left, loan, max(0, start + loan - left))
    }
}
