import Foundation
import GameCore
import Countries

public struct CountryEconomy: Equatable, Sendable, Identifiable {
    public enum Phase: String, Sendable {
        case boom, steady, slowdown, recession
    }

    public struct Event: Equatable, Sendable {
        public var kind: String
        public var goods: [String]
        public var supply: Double
        public var startsIn: Int
        public var stepsLeft: Int
        public var total = 0
    }

    public struct Move: Equatable, Sendable {
        public var good: String
        public var change: Double
        public var reason: String
        public var input: String
    }

    public var code: String
    public var phase: Phase
    public var nextPhase: Phase?
    public var stepsLeft: Int
    public var demand: Double
    public var growth: Double
    public var inflation: Double
    public var policyRate: Double
    public var previousRate: Double
    public var fx: Double
    public var unemployment: Double
    public var wageIndex: Double
    public var fuel: Double
    public var history: [Double]
    public var events: [Event]
    public var moves: [Move]
    public var id: String { code }

    public static let demandRange = 0.85...1.08
    public static let wageRange = 0.97...1.08
    public static let announceWithin = 14

    public init?(json j: JSONValue) {
        let code = j["country"].string
        guard !code.isEmpty else { return nil }
        func number(_ key: String, _ standard: Double, _ range: ClosedRange<Double>) -> Double {
            if case .number(let v) = j[key], v.isFinite { return clamp(v, range.lowerBound, range.upperBound) }
            return standard
        }
        self.code = code
        phase = Phase(rawValue: j["phase"].string) ?? .steady
        nextPhase = Phase(rawValue: j["nextPhase"].string)
        stepsLeft = max(0, j["stepsLeft"].int)
        demand = number("demand", 1, Self.demandRange)
        growth = number("growth", 0, -0.2...0.2)
        inflation = number("inflation", 0.025, 0...0.1)
        policyRate = number("policyRate", 0.0375, 0.0025...0.2)
        previousRate = number("previousRate", policyRate, 0.0025...0.2)
        fx = number("fx", 1, 0.9...1.1)
        unemployment = number("unemployment", 0.05, 0.025...0.12)
        wageIndex = number("wageIndex", 1, Self.wageRange)
        fuel = number("fuel", 1, 0.5...2.5)
        history = j["history"].array.map(\.double)
        events = j["events"].array.map {
            Event(kind: $0["kind"].string, goods: $0["goods"].array.map(\.string), supply: $0["supply"].double, startsIn: $0["startsIn"].int, stepsLeft: $0["stepsLeft"].int,
                  total: $0["total"].int)
        }
        moves = j["moves"].array.map { Move(good: $0["good"].string, change: $0["change"].double, reason: $0["reason"].string, input: $0["input"].string) }
    }

    public var json: JSONValue {
        var o: [String: JSONValue] = ["country": .string(code), "phase": .string(phase.rawValue), "stepsLeft": .number(Double(stepsLeft)), "demand": .number(demand),
                                      "growth": .number(growth), "inflation": .number(inflation), "policyRate": .number(policyRate), "previousRate": .number(previousRate),
                                      "fx": .number(fx), "unemployment": .number(unemployment), "wageIndex": .number(wageIndex), "fuel": .number(fuel),
                                      "history": .array(history.map { .number($0) })]
        if let nextPhase { o["nextPhase"] = .string(nextPhase.rawValue) }
        o["events"] = .array(events.map { e in
            .object(["kind": .string(e.kind), "goods": .array(e.goods.map { .string($0) }), "supply": .number(e.supply), "startsIn": .number(Double(e.startsIn)),
                     "stepsLeft": .number(Double(e.stepsLeft)), "total": .number(Double(e.total))])
        })
        o["moves"] = .array(moves.map { m in
            .object(["good": .string(m.good), "change": .number(m.change), "reason": .string(m.reason), "input": .string(m.input)])
        })
        return .object(o)
    }
}

public struct WorldEconomyBoard: Decodable, Equatable, Sendable {
    public var countries: [CountryEconomy]

    public init(countries: [CountryEconomy]) { self.countries = countries }

    public init(json: JSONValue) { countries = json["countries"].array.compactMap { CountryEconomy(json: $0) } }

    public init(from decoder: Decoder) throws { self.init(json: try JSONValue(from: decoder)) }
}

public enum SharedEconomy {
    public static let key = "weco"

    public static func realTime(_ steps: Int) -> String {
        steps <= 1 ? "about 1 day, real time" : "about \(steps) days, real time"
    }

    public static func isShared(_ s: GameState) -> Bool { s.rest[key] != nil }

    public static func country(_ s: GameState, _ code: String) -> CountryEconomy? {
        guard let store = s.rest[key] else { return nil }
        return CountryEconomy(json: store[code])
    }

    public static func demand(_ s: GameState, countryCode: String) -> Double {
        guard let value = s.rest[key]?[countryCode]["demand"], case .number(let demand) = value else { return s.economy.demand }
        return demand
    }

    public static func wageIndex(_ s: GameState, countryCode: String) -> Double {
        guard let value = s.rest[key]?[countryCode]["wageIndex"], case .number(let index) = value else { return 1 }
        return index
    }

    public static func apply(_ s: inout GameState, board: WorldEconomyBoard?, countries: CountryBook) {
        let first = !isShared(s)
        var store = s.rest[key]?.object ?? [:]
        let before = country(s, s.homeCountryCode)
        for country in board?.countries ?? [] where countries[country.code] != nil { store[country.code] = country.json }
        s.rest[key] = .object(store)
        var economy = s.economy
        if first {
            economy.phase = CountryEconomy.Phase.steady.rawValue
            economy.demand = 1
        }
        guard let home = country(s, s.homeCountryCode) else {
            s.economy = economy
            return
        }
        announce(&s, home: home, before: before, countries: countries)
        economy.phase = home.phase.rawValue
        economy.weeksLeftInPhase = home.stepsLeft
        economy.demand = home.demand
        economy.inflation = home.inflation
        economy.policyRate = home.policyRate
        economy.fuel = home.fuel
        s.economy = economy
        var drift = s.exchangeRates.values
        for c in countries.countries where c.code != s.homeCountryCode {
            guard let other = country(s, c.code) else { continue }
            drift[c.code] = c.currencyCode == countries[s.homeCountryCode]?.currencyCode ? 1 : clamp(other.fx / home.fx, 0.8, 1.25)
        }
        s.exchangeRates = GameState.ExchangeDrift(drift)
    }

    private static func announce(_ s: inout GameState, home: CountryEconomy, before: CountryEconomy?, countries: CountryBook) {
        guard let before else { return }
        if home.phase != before.phase {
            s.news("The economy shifts to a \"\(home.phase.rawValue)\" phase.", tone: home.phase == .recession ? "bad" : home.phase == .boom ? "good" : "n")
        } else if home.nextPhase == .recession && before.nextPhase != .recession {
            s.news("A recession is expected in \(SharedEconomy.realTime(home.stepsLeft)). Keep some cash ready.", tone: "bad")
        }
        if abs(home.policyRate - before.policyRate) > 0.0001, let country = countries[s.homeCountryCode] {
            let bank = country.pack["authorities"]["cb"].string
            s.news("\(bank) \(home.policyRate > before.policyRate ? "raises" : "cuts") the policy rate to \(Figures.percent(home.policyRate, decimals: 2)).",
                   tone: home.policyRate > before.policyRate ? "bad" : "good")
        }
    }
}

extension CountryEconomy {
    public enum Mood: Sendable {
        case good, calm, warning, bad
    }

    public var word: String {
        switch phase {
        case .boom: return "Booming"
        case .slowdown: return "Slowing"
        case .recession: return "Recession"
        case .steady: return demand < 0.985 ? "Recovering" : "Steady"
        }
    }

    public var mood: Mood {
        switch phase {
        case .boom: return .good
        case .slowdown: return .warning
        case .recession: return .bad
        case .steady: return demand < 0.985 ? .good : .calm
        }
    }

    public var headline: String {
        switch phase {
        case .boom: return "Booming"
        case .slowdown: return "Slowing down"
        case .recession: return "In recession"
        case .steady: return demand < 0.985 ? "Recovering" : "Steady"
        }
    }

    public func salesLine(sensitivity: Double) -> String? {
        let change = (demand - 1) * sensitivity
        guard abs(change) >= 0.005 else { return nil }
        return "Shops sell \(Figures.percent(abs(change), decimals: 0)) \(change < 0 ? "less" : "more")"
    }

    public var warning: String? {
        if nextPhase == .recession && phase != .recession { return "A recession is likely in \(SharedEconomy.realTime(stepsLeft)). Keep some cash ready." }
        if phase == .recession, let nextPhase, nextPhase != .recession { return "Recovery is expected in \(SharedEconomy.realTime(stepsLeft))." }
        return nil
    }

    public var reasons: [String] {
        var out: [String] = []
        if abs(policyRate - previousRate) > 0.0001 {
            let way = policyRate > previousRate ? "Loans got dearer" : "Loans got cheaper"
            out.append("\(way): interest went from \(Figures.percent(previousRate, decimals: 2)) to \(Figures.percent(policyRate, decimals: 2)).")
        }
        if wageIndex >= 1.01 { out.append("Workers are scarce, so new staff ask \(Figures.percent(wageIndex - 1, decimals: 1)) more.") }
        if wageIndex <= 0.99 { out.append("Jobs are scarce: \(Figures.percent(unemployment, decimals: 1)) are out of work.") }
        for event in events where event.startsIn == 0 {
            switch event.kind {
            case "drought": out.append("A drought: farms make \(Figures.percent(1 - event.supply, decimals: 0)) less.")
            case "strike": out.append("A strike: works make \(Figures.percent(1 - event.supply, decimals: 0)) less.")
            case "shortage": out.append("A shortage of one raw material.")
            default: break
            }
        }
        return out
    }
}

extension CountryEconomy.Move {
    public func line(name: (String) -> String) -> String? {
        switch reason {
        case "drought": return "Drought, \(name(good).lowercased()) is scarce"
        case "strike": return "Strike, less is made"
        case "shortage": return "Shortage, less is made"
        case "input_dearer": return input.isEmpty ? nil : "\(name(input)) costs more"
        case "input_cheaper": return input.isEmpty ? nil : "\(name(input)) is cheaper"
        case "short": return "More buyers than sellers"
        case "surplus": return "More made than bought"
        default: return nil
        }
    }
}

extension CountryEconomy.Event {
    public func title(country: String, name: (String) -> String) -> String {
        switch kind {
        case "drought": return "Drought in \(country)"
        case "strike": return "Strike in \(country)"
        default: return "\(goods.first.map(name) ?? "Goods") shortage in \(country)"
        }
    }

    public var timing: String { startsIn > 0 ? "Starts in \(SharedEconomy.realTime(startsIn))" : "Ends in \(SharedEconomy.realTime(stepsLeft))" }

    public var effect: String {
        switch kind {
        case "drought": return "Grain and other crops are scarce, so they cost more."
        case "strike": return "Less is made, so building materials and food cost more."
        default: return "Less comes out of the ground, so it costs more."
        }
    }
}
