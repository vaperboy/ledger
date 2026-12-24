import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Investments

public enum WorldWeek {
    public static func economy(_ s: inout GameState, data: GameData) {
        var E = s.economy
        let shared = SharedEconomy.isShared(s)
        if !shared { E.weeksLeftInPhase -= 1 }
        if !shared && E.weeksLeftInPhase <= 0 {
            var next: [String: [String]] = [:]
            next["boom"] = ["steady", "slowdown"]
            next["steady"] = ["boom", "slowdown", "steady"]
            next["slowdown"] = ["recession", "steady"]
            next["recession"] = ["steady", "steady", "boom"]
            E.phase = s.random.pick(next[E.phase] ?? ["steady"])
            E.weeksLeftInPhase = s.random.int(20, 80)
            s.news("The economy shifts to a \"\(E.phase)\" phase.", tone: E.phase == "recession" ? "bad" : E.phase == "boom" ? "good" : "n")
        }
        let targets: [String: Double] = ["boom": 1.05, "steady": 1.0, "slowdown": 0.96, "recession": 0.9]
        let tgt = targets[E.phase] ?? 1
        if !shared { E.demand += (tgt - E.demand) * 0.04 + s.random.gauss() * 0.002 }
        func meanRevert(_ x: Double, _ m: Double, _ k: Double, _ v: Double, _ r: inout DeterministicRandom) -> Double { x + (m - x) * k + r.gauss() * v }
        E.power = EnergyMarket.step(index: E.power, target: EnergyMarket.prepare(&s, data: data), noise: s.random.gauss(), band: s.worldRules.powerBand)
        CommodityMarket.step(&s, economy: &E)
        if let home = SharedEconomy.country(s, s.homeCountryCode) { E.fuel = home.fuel }
        E.freight = clamp(meanRevert(E.freight, E.demand, 0.04, 0.03, &s.random), 0.5, 2.2)
        E.housing = clamp(E.housing * (1 + 0.0007 + (E.demand - 1) * 0.004 - (E.policyRate - 0.04) * 0.012 / 4 + s.random.gauss() * 0.0025), 0.6, 2.2)
        if !shared { E.inflation = clamp(E.inflation + (0.025 + (E.demand - 1) * 0.15 - E.inflation) * 0.01 + s.random.gauss() * 0.0003, 0.0, 0.1) }
        E.inflationIndex *= pow(1 + E.inflation, 1.0 / 52)
        s.economy = E
        EnergyMarket.record(&s)
        if !shared && GameCalendar.isMonthEnd(week: s.week) {
            let home = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode)
            let want = clamp(home.startingPolicyRate + (E.inflation - 0.03) * 0.9 + (E.demand - 1) * 0.5, 0.0025, 0.2)
            if abs(want - s.economy.policyRate) > 0.0035 && s.random.chance(0.35) {
                let old = s.economy.policyRate
                s.economy.policyRate = jsRound((old + (want > old ? 0.0025 : -0.0025)) * 10000) / 10000
                let bank = home.pack["authorities"]["cb"].string
                s.news("\(bank) \(s.economy.policyRate > old ? "raises" : "cuts") the policy rate to \(Figures.percent(s.economy.policyRate, decimals: 2)).", tone: s.economy.policyRate > old ? "bad" : "good")
            }
        }
    }

    static func newMarket(_ s: inout GameState, key: String, _ co0: Company, _ bd: Trade, data: GameData) -> JSONValue {
        let city = data.countries.city(co0.cityID, preferring: co0.countryCode)?.city
        let scale = (bd.family == "fin" || bd.family == "energy") ? 0.3 : 1.0
        let density = city.map { CityMarket.rivalDensity(trade: bd.id, country: data.countries.resolve(co0.countryCode, orHome: s.homeCountryCode), city: $0, tables: data.balance.cityMarket) } ?? 1
        return .object(["key": .string(key), "n": .number(max(1, jsRound(1 + (city?.population ?? 100) / 120 * density + s.random.range(0, 2) * scale))),
                        "pi": 1.0, "str": .number(s.random.range(0.3, 0.8) + CityMarket.rivalStrengthBoost(trade: bd.id, city: city, tables: data.balance.cityMarket)),
                        "aggr": .number(s.random.range(0.2, 0.9)),
                        "since": 0, "uw": 0, "calls": 0, "ev": 0])
    }

    public static func openMarkets(_ s: inout GameState, data: GameData) {
        var mk = s.rest[StateKey.cityMarkets] ?? .object([:])
        var added = false
        for c in s.companies where c.status == .open && c.type != "club" {
            let key = c.type + "|" + c.cityID
            guard mk[key].isNull, let bd = data.catalog[c.type] else { continue }
            mk[key] = newMarket(&s, key: key, c, bd, data: data)
            added = true
        }
        if added { s.rest[StateKey.cityMarkets] = mk }
    }

    public static func competitors(_ s: inout GameState, data: GameData) {
        var groups: [String: [Int]] = [:]
        for (i, c) in s.companies.enumerated() where c.status == .open && c.type != "club" {
            groups[c.type + "|" + c.cityID, default: []].append(i)
        }
        var mk = s.rest[StateKey.cityMarkets] ?? .object([:])
        for key in groups.keys.sorted() {
            guard let idxs = groups[key], let first = idxs.first else { continue }
            let co0 = s.companies[first]
            guard let bd = data.catalog[co0.type] else { continue }
            var m = mk[key]
            if m.isNull { m = newMarket(&s, key: key, co0, bd, data: data) }
            Competitors.ensure(&s, &m, key: key, company: co0, trade: bd, data: data)
            Competitors.syncReal(&s, &m, key: key, company: co0, trade: bd, data: data)
            Competitors.drift(&s, &m)
            var pi = m["pi"].double
            var share = 0.0
            let w = World(state: s, data: data)
            for i in idxs {
                let co = s.companies[i]
                let p = Pricing.priceIndex(co, w)
                let marketRev = max(1, (bd.normalDemand == 0 ? 1 : bd.normalDemand) * bd.ticket * (w.city(co)?.demand ?? 1) * (m["n"].double + 1))
                share += co.lastWeekRevenue / marketRev
                let aggr = m["aggr"].double
                if p < pi - 0.035 && s.random.chance(0.12 * aggr) {
                    Competitors.cut(&s, &m, key: key, to: p + 0.01, company: co, companies: idxs, data: data)
                    pi = m["pi"].double
                } else if p > pi + 0.07 && s.random.chance(0.04 * aggr) {
                    Competitors.raise(&m, by: 0.03)
                    pi = m["pi"].double
                }
                let monthRev = co.activity.month["rev"] ?? 0
                if p < 0.9 && co.lastWeekRevenue > 0 && monthRev > 0 && PeriodTotals.expenses(co.activity.month) > monthRev * 1.05 { m["uw"] = .number(m["uw"].double + 1) }
                else { m["uw"] = .number(max(0, m["uw"].double - 1)) }
            }
            disruption(&s, &m, key: key, idxs, bd, data)
            if share > 0.4 && m["uw"].double > 6 && s.random.chance(0.06) { m["uw"] = 0 }
            let country = data.countries.resolve(co0.countryCode, orHome: s.homeCountryCode)
            let carried: Double = data.countries.city(co0.cityID, preferring: co0.countryCode)
                .map { CityMarket.expectedRivals(trade: bd, country: country, city: $0.city, tables: data.balance.cityMarket) } ?? m["n"].double
            let short: Bool = m["n"].double < carried
            let crowded: Bool = m["n"].double > carried + 1
            if s.random.chance((0.0035 + (s.economy.demand > 1.02 ? 0.002 : 0)) * (short ? 3 : crowded ? 0.25 : 1)) && m["n"].double < 10 {
                Competitors.enter(&s, &m, key: key, company: co0, companies: idxs, trade: bd, data: data)
            } else if s.random.chance((0.0025 + (s.economy.demand < 0.96 ? 0.003 : 0)) * (crowded ? 3 : short ? 0.25 : 1)) && m["n"].double > 1 {
                Competitors.leave(&s, &m, company: co0, data: data)
            }
            mk[key] = m
        }
        s.rest[StateKey.cityMarkets] = mk
        MarketPrices.weekly(&s, data: data)
    }

    static func disruption(_ s: inout GameState, _ m: inout JSONValue, key: String, _ idxs: [Int], _ bd: Trade, _ data: GameData) {
        let c0 = s.companies[idxs[0]]
        if !m["dis"].isNull {
            let d = m["dis"]
            if Double(s.week) - d["w0"].double > d["dur"].double || s.random.chance(0.004) {
                s.note("\(d["name"].string), run by \(d["ow"].string), is shut down by regulators. Prices recover.", tone: "good", companyID: c0.id)
                m["dis"] = .null
                m["dcool"] = .number(Double(s.week + 52))
            }
            return
        }
        if s.week < 30 || (!m["dcool"].isNull && Double(s.week) < m["dcool"].double) || bd.family == "fin" || bd.family == "energy" { return }
        let pl = data.countries[c0.countryCode]?.priceLevel ?? 1
        guard s.random.chance(0.0016 * (0.6 + pl)) else { return }
        guard let entrant = Competitors.cheapEntrant(&s, m, key: key, company: c0, trade: bd, data: data) else { return }
        let reasons = ["uses undeclared cheap labour", "dumps products below cost", "found a loophole in the licensing rules", "is backed by investors and burning cash", "skips costly safety routines"]
        let depth = s.random.range(0.12, 0.32), dur = s.random.int(40, 110)
        let why = s.random.pick(reasons)
        m["dis"] = .object(["w0": .number(Double(s.week)), "depth": .number(depth), "dur": .number(Double(dur)), "name": entrant["nm"], "ow": entrant["ow"], "pid": entrant["pid"], "why": .string(why)])
        for i in idxs {
            let co = s.companies[i]
            let city = data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? "town"
            s.addMessage(from: "Market", title: "\(entrant["nm"].string) undercuts the market",
                         body: "\(entrant["ow"].string) runs \(entrant["nm"].string), which \(why) and sells far below normal prices in \(city). Expensive operations are hit hardest. You can cut costs, lower prices, or build quality and brand to keep loyal customers.",
                         companyID: co.id, tone: "bad")
        }
    }
}
