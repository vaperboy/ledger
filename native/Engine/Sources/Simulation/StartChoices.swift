import Foundation
import GameCore
import Countries
import Businesses

public enum StartChoices {
    public static let count = 4
    static let key = "startPick"
    static let sharpness = 6.0

    public static func day(_ date: Date) -> Int { Int(saturating: floor(date.timeIntervalSince1970 / 86_400)) }

    public static func pick(_ supply: [TradeSupply], seed: Int, day: Int) -> [String] {
        let ordered: [(supply: TradeSupply, order: Double)] = supply.map { (s: TradeSupply) -> (supply: TradeSupply, order: Double) in
            let roll = max(1e-12, HashedRandom.first("start:\(seed):\(day):\(s.cityID):\(s.tradeID)"))
            return (s, -log(roll) / exp(sharpness * s.shortage))
        }.sorted { ($0.order, $0.supply.tradeID) < ($1.order, $1.supply.tradeID) }
        var kinds: Set<String> = []
        var chosen: [TradeSupply] = []
        for entry in ordered where chosen.count < count {
            guard let kind = TradeSupplyBook.rows[entry.supply.tradeID]?.kind, !kinds.contains(kind) else { continue }
            kinds.insert(kind)
            chosen.append(entry.supply)
        }
        return chosen.map { $0.tradeID }.sorted { HashedRandom.first("shown:\(seed):\(day):\($0)") < HashedRandom.first("shown:\(seed):\(day):\($1)") }
    }
}

public extension GameEngine {
    var isFirstFounding: Bool { state.companies.isEmpty }

    func startCandidates() -> [String] {
        let city = openCityID
        let rows = tradePickerRows(cityID: city)
        return TradeUnlocks.starterIDs.filter { (id: String) -> Bool in
            guard let row = rows.first(where: { $0.tradeID == id }), row.blocked == nil, row.isFunded, row.startUpCost != nil,
                  let bd = data.catalog[id], SpecialFamilies.isStartable(bd) else { return false }
            let size = affordableStartSize(tradeID: id, cityID: city) ?? CompanySetup.recommendedSize(bd, city: TradeSupplyBook.openCity(homeCountry))
            guard let plan = newCompanyPlan(tradeID: id, cityID: city, size: size, choices: suggestedChoices(tradeID: id, cityID: city, size: size), withAlternatives: false) else { return false }
            return plan.firstRun?.refusal == nil && plan.registrationShortfall <= 0 && plan.shortfall <= 0
        }
    }

    func storedStartChoices(day: Int) -> [String]? {
        guard let held = state.rest[StartChoices.key], held["d"].int == day, held["c"].string == openCityID else { return nil }
        let trades = held["t"].array.map { $0.string }
        return trades.isEmpty ? nil : trades
    }

    func startChoices(day: Int, counts: [String: CityTradeCount]? = nil) -> [String] {
        if let held = storedStartChoices(day: day) { return held }
        return StartChoices.pick(tradeSupply(day: day, counts: counts, tradeIDs: startCandidates()), seed: state.seed, day: day)
    }

    @discardableResult
    mutating func holdStartChoices(day: Int, counts: [String: CityTradeCount]? = nil) -> [String] {
        keepStartChoices(startChoices(day: day, counts: counts), day: day)
    }

    @discardableResult
    mutating func keepStartChoices(_ chosen: [String], day: Int) -> [String] {
        if let held = storedStartChoices(day: day) { return held }
        guard !chosen.isEmpty else { return [] }
        let record: JSONValue = .object(["d": .number(Double(day)), "c": .string(openCityID), "t": .array(chosen.map { .string($0) })])
        update { s, _, _ in s.rest[StartChoices.key] = record }
        return chosen
    }
}
