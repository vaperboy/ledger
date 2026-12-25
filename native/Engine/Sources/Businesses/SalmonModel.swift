import Foundation
import GameCore
import Countries
import Finance

public enum SalmonModel {
    public struct Cohort: Equatable {
        public var n: Double, kg: Double, age: Double, dead: Double, illness: Double
        public var cost: Double
        public var out: Int = 0
        init(_ j: JSONValue) { n = j["n"].double; kg = j["kg"].double; age = j["age"].double; dead = j["dead"].double; illness = j["illx"].double; cost = j["cost"].double; out = j["out"].int }
        var json: JSONValue { .object(["n": .number(n), "kg": .number(kg), "age": .number(age), "dead": .number(dead), "illx": .number(illness), "cost": .number(cost), "out": .number(Double(out))]) }
        public init(n: Double, kg: Double, age: Double, dead: Double, illness: Double, cost: Double = 0) { self.n = n; self.kg = kg; self.age = age; self.dead = dead; self.illness = illness; self.cost = cost }
    }

    public static func spotPerKilo(economy salmon: Double) -> Double { 84 * salmon }

    public static func smoltCount(tonnes: Double, densityCapacityEffect k: Double) -> Double { jsRound(tonnes / 4.6 * 1000 * 0.98 / k) }
    public static func smoltCost(count: Double, inflationIndex: Double) -> Double { count * 14.5 * inflationIndex }

    public static func growWeek(_ c: inout Cohort, growWeeks: Double, growthQuality: Double, illness ill: Double, feedChange: Double, month: Int, diseaseHit: Bool,
                                lice: SpecialRules.Lice = .none, density: Double = 1) -> Double {
        c.age += 1
        let resting = c.out > 0
        let excess = max(0, c.illness - lice.harmless)
        let slow = 1 - min(lice.maxSlow, excess * lice.slowPerPoint)
        let g = resting ? 0 : growth(age: c.age, growWeeks: growWeeks, growthQuality: growthQuality, month: month) * slow
        c.kg += g
        let mort = 0.0016 * ill * (1 + excess * lice.deathsPerPoint) + (diseaseHit ? 0.04 : 0)
        let dead = c.n * min(0.5, mort)
        c.n -= dead
        c.dead += dead
        if resting {
            c.out -= 1
        } else {
            let target = lice.target(month: month, density: density)
            c.illness = target + (c.illness - target) * (1 - (c.illness > target ? lice.fall : lice.rise))
        }
        return g * c.n * 1.25 * 27 * (1 + feedChange)
    }

    public static let harvestKilos = 5.1

    static func growth(age: Double, growWeeks: Double, growthQuality: Double, month: Int) -> Double {
        let summer = [6, 7, 8, 9].contains(month) ? 1.0 : 0.5
        return (5.3 - 0.1) / growWeeks * growthQuality * (1 + 0.15 * sin(age / 6)) * (0.8 + 0.4 * summer)
    }

    public static func harvestTonnes(fish: Double, kilosEach: Double) -> Double { fish * kilosEach * 0.88 / 1000 }

    public static func weeksToRipe(kilos: Double, age: Double, growWeeks: Double, growthQuality: Double, week: Int) -> Int? {
        var kg = kilos, a = age, passed = 0
        while kg < harvestKilos {
            if passed >= 520 { return nil }
            a += 1
            kg += growth(age: a, growWeeks: growWeeks, growthQuality: growthQuality, month: GameCalendar.month(week: week + passed))
            passed += 1
        }
        return passed
    }

    public static func weeksToRipe(_ s: GameState, _ co: Company, data: GameData) -> [Int?] {
        guard let bd = data.catalog[co.type] else { return [] }
        let quality = 1 + Knobs.effect(co, bd, "q", World(state: s, data: data), sum: true) * 0.01
        return co.value(CompanyKey.tradeModel)["coh"].array.map {
            weeksToRipe(kilos: $0["kg"].double, age: $0["age"].double, growWeeks: bd.trait("grow") ?? 78, growthQuality: quality, week: s.week)
        }
    }

    public static func stockingCost(_ s: GameState, _ co: Company, data: GameData) -> Double {
        guard let bd = data.catalog[co.type] else { return 0 }
        let count = smoltCount(tonnes: bd.trait("tonnes") ?? 3500, densityCapacityEffect: Knobs.effect(co, bd, "k", World(state: s, data: data)))
        return smoltCost(count: count, inflationIndex: s.economy.inflationIndex)
    }

    public struct StepResult { public var revenue = 0.0, cogs = 0.0, harvestCost = 0.0, biomass = 0.0, tonnes = 0.0; public var harvests: [(tonnes: Double, revenue: Double)] = [] }

    public static func step(_ cohorts: inout [Cohort], growWeeks: Double, growthQuality: Double, illness: Double, feedChange: Double, month: Int, spot: Double, harvest: Bool, diseaseHits: [Bool],
                            lice: SpecialRules.Lice = .none, density: Double = 1) -> StepResult {
        var r = StepResult()
        for k in cohorts.indices {
            let feed = growWeek(&cohorts[k], growWeeks: growWeeks, growthQuality: growthQuality, illness: illness, feedChange: feedChange, month: month, diseaseHit: diseaseHits[k], lice: lice, density: density)
            let biomass = cohorts[k].n * cohorts[k].kg / 1000
            r.cogs += feed
            r.biomass += biomass
            cohorts[k].cost += feed + biomass * 1000 * 0.15
        }
        var kept: [Cohort] = []
        for c in cohorts {
            if c.kg >= harvestKilos && harvest && c.out == 0 {
                let t = harvestTonnes(fish: c.n, kilosEach: c.kg)
                r.revenue += t * 1000 * spot
                r.tonnes += t
                r.harvestCost += c.cost
                r.harvests.append((t, t * 1000 * spot))
            } else { kept.append(c) }
        }
        cohorts = kept
        r.cogs += r.biomass * 1000 * 0.15
        return r
    }

    static func context(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData) -> CompanyWeek.WeekContext {
        var co = s.companies[i]
        var fm = co.value(CompanyKey.tradeModel)
        var cohorts = fm["coh"].array.map { Cohort($0) }
        let w = World(state: s, data: data)
        let feedChange = Knobs.effect(co, bd, "c", w, sum: true)
        let growthQuality = 1 + Knobs.effect(co, bd, "q", w, sum: true) * 0.01
        let ill = Knobs.effect(co, bd, "r", w)
        let tonnes = bd.trait("tonnes") ?? 3500, grow = bd.trait("grow") ?? 78
        let month = GameCalendar.month(week: s.week)
        let autoStock = co.value(CompanyKey.flags)["autoStock"].isNull || co.value(CompanyKey.flags)["autoStock"].double != 0
        let harvestOn = co.value(CompanyKey.flags)["harvest"].isNull || co.value(CompanyKey.flags)["harvest"].double != 0
        if autoStock, cohorts.count < 2, cohorts.isEmpty || (cohorts.last?.age ?? 0) > 38 {
            let n = smoltCount(tonnes: tonnes, densityCapacityEffect: Knobs.effect(co, bd, "k", w))
            let cost = smoltCost(count: n, inflationIndex: s.economy.inflationIndex)
            if s.cash > cost * 1.1 {
                let before = s.cash
                Payments.companyPays(&s, companyID: co.id, amount: cost, category: nil, label: "Smolt")
                let paid = before - s.cash
                s.companies[i].inventory += paid
                cohorts.append(Cohort(n: n, kg: 0.1, age: 0, dead: 0, illness: 0, cost: paid))
                s.note("New salmon cohort stocked at \(co.name).", tone: "n", companyID: co.id)
            }
        }
        let lice = SpecialRules.values.lice
        let density = Knobs.effect(co, bd, "k", w)
        if let mid = co.managerID, s.people[mid] != nil, co.status == .open {
            for k in cohorts.indices where cohorts[k].out == 0 && cohorts[k].illness >= lice.treatAt {
                let cost = treatmentCost(fish: cohorts[k].n, inflationIndex: s.economy.inflationIndex)
                guard s.cash > cost * 2 else { continue }
                Payments.companyPays(&s, companyID: co.id, amount: cost, category: "oth", label: "Lice treatment")
                cohorts[k].illness *= lice.treatmentKeeps
                cohorts[k].out = lice.treatmentWeeks
            }
        }
        let spot = spotPerKilo(economy: s.economy.salmon)
        var hits: [Bool] = []
        for _ in cohorts { hits.append(s.random.chance(0.002 * ill)) }
        let r = step(&cohorts, growWeeks: grow, growthQuality: growthQuality, illness: ill, feedChange: feedChange, month: month, spot: spot, harvest: harvestOn, diseaseHits: hits, lice: lice, density: density)
        let rev = r.revenue, cogs = r.cogs, biomass = r.biomass, units = r.tonnes
        co = s.companies[i]
        let cur = Currency(country: data.countries.resolve(co.countryCode, orHome: s.homeCountryCode), rates: ExchangeRates(drift: s.exchangeRates.values))
        for h in r.harvests { s.note("Harvest at \(co.name): \(Int(saturating: jsRound(h.tonnes))) tonnes sold at \(Int(saturating: jsRound(spot))) per kg = \(cur.amount(h.revenue)).", tone: "good", companyID: co.id) }
        let kept = cohorts
        fm["coh"] = .array(kept.map { $0.json })
        fm["bio"] = .number(biomass)
        fm["price"] = .number(spot)
        co.set(CompanyKey.tradeModel, fm)
        s.companies[i] = co
        var ctx = CompanyWeek.WeekContext(units: units, rev: rev, cogs: cogs, D: 0, cap: 0, util: 0.7, price: spot * 1000, paidDuringWeek: 0)
        ctx.stockChange = cogs - r.harvestCost
        return ctx
    }

    public static func treatmentCost(fish: Double, inflationIndex: Double) -> Double {
        jsRound(fish * SpecialRules.values.lice.treatmentCostPerFish * inflationIndex)
    }

    public enum PenResult: Equatable, Sendable {
        case done(Double)
        case cash, resting, notRipe, clean, gone
    }

    public static func treat(_ s: inout GameState, companyIndex i: Int, pen: Int) -> PenResult {
        var fm = s.companies[i].value(CompanyKey.tradeModel)
        var cohorts = fm["coh"].array.map { Cohort($0) }
        guard cohorts.indices.contains(pen) else { return .gone }
        let lice = SpecialRules.values.lice
        if cohorts[pen].out > 0 { return .resting }
        if cohorts[pen].illness < lice.harmless { return .clean }
        let cost = treatmentCost(fish: cohorts[pen].n, inflationIndex: s.economy.inflationIndex)
        if s.cash < cost { return .cash }
        Payments.companyPays(&s, companyID: s.companies[i].id, amount: cost, category: "oth", label: "Lice treatment")
        cohorts[pen].illness *= lice.treatmentKeeps
        cohorts[pen].out = lice.treatmentWeeks
        fm = s.companies[i].value(CompanyKey.tradeModel)
        fm["coh"] = .array(cohorts.map { $0.json })
        s.companies[i].set(CompanyKey.tradeModel, fm)
        return .done(cost)
    }

    public static func harvestNow(_ s: inout GameState, companyIndex i: Int, pen: Int) -> PenResult {
        var fm = s.companies[i].value(CompanyKey.tradeModel)
        var cohorts = fm["coh"].array.map { Cohort($0) }
        guard cohorts.indices.contains(pen) else { return .gone }
        let c = cohorts[pen]
        if c.out > 0 { return .resting }
        if c.kg < harvestKilos { return .notRipe }
        let id = s.companies[i].id
        let tonnes = harvestTonnes(fish: c.n, kilosEach: c.kg)
        let revenue = jsRound(tonnes * 1000 * spotPerKilo(economy: s.economy.salmon))
        cohorts.remove(at: pen)
        fm["coh"] = .array(cohorts.map { $0.json })
        fm["bio"] = .number(cohorts.reduce(0) { $0 + $1.n * $1.kg / 1000 })
        s.companies[i].set(CompanyKey.tradeModel, fm)
        Payments.companyReceives(&s, companyID: id, amount: revenue, category: "rev", label: "Salmon sold")
        let carried = jsRound(min(c.cost, max(0, s.companies[i].inventory)))
        if carried > 0 {
            s.companies[i].inventory -= carried
            Payments.book(&s, companyID: id, category: "cogs", amount: carried)
        }
        var activity = s.companies[i].activity
        activity.addUnits(tonnes)
        s.companies[i].activity = activity
        return .done(revenue)
    }

    public static func applyIllness(_ s: inout GameState, companyIndex i: Int, amount: Double) {
        guard amount != 0 else { return }
        var fm = s.companies[i].value(CompanyKey.tradeModel)
        fm["coh"] = .array(fm["coh"].array.map { var c = $0; c["illx"] = .number(c["illx"].double + amount); return c })
        s.companies[i].set(CompanyKey.tradeModel, fm)
    }

    public static func firstStockingCash(_ bd: Trade) -> Double { (bd.trait("tonnes") ?? 3500) / 4.6 * 1000 * 14.5 }

    public static func startupBuffer(_ bd: Trade, size: Double, country: Country) -> Double {
        country.costIndex * 2_300_000 * pow(size, 0.9) * 0.85 * ((bd.trait("grow") ?? 78) + 26)
    }

    public struct FishCohort: Identifiable, Equatable, Sendable {
        public var id: Int
        public var age: Int
        public var fish: Double
        public var kilosEach: Double
        public var readyShare: Double
        public var illness: Double
        public var harvestTonnes: Double
        public var weeksOut: Int
        public var isRipe: Bool { readyShare >= 1 }
    }
    public static func cohorts(_ co: Company) -> [FishCohort] {
        co.value(CompanyKey.tradeModel)["coh"].array.enumerated().map { FishCohort(id: $0.offset, age: $0.element["age"].int, fish: $0.element["n"].double, kilosEach: $0.element["kg"].double, readyShare: min(1, $0.element["kg"].double / harvestKilos),
                                                                                  illness: $0.element["illx"].double, harvestTonnes: harvestTonnes(fish: $0.element["n"].double, kilosEach: $0.element["kg"].double),
                                                                                  weeksOut: $0.element["out"].int) }
    }
}
