import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public enum StartBudget: String, CaseIterable, Sendable { case small, medium, large }

public struct StartCostTiers: Equatable, Sendable {
    public var lowTop: Double
    public var midTop: Double
    public func budget(for cost: Double) -> StartBudget { cost <= lowTop ? .small : cost <= midTop ? .medium : .large }
}

public extension Trade {
    var isHandsOff: Bool { ownerFTE < 0.5 }
    var needsOwnerSkill: Bool { ownerFTE >= 1 }
}

public struct StartFacts: Equatable, Sendable {
    public var tradeID: String
    public var name: String
    public var family: String
    public var cityID: String
    public var cityName: String
    public var size: Double
    public var staffCount: Int
    public var startCost: Double
    public var payNow: Double
    public var cashLeft: Double
    public var companyCash: Double
    public var weeklyCosts: Double
    public var runwayWeeks: Int?
    public var costTier: StartBudget
    public var handsOff: Bool
    public var needsSkill: Bool
    public var skillName: String
    public var shortfall: Double
    public var invest: Double
}

public struct StartRuns: Equatable, Sendable {
    public struct Run: Equatable, Sendable {
        public var firstMonth: Double
        public var weeklyRate: Double
        public var lostMoneyAtWeek12: Bool
        public var ranOut: Bool
    }
    public var runs: [Run]
    public var closeReturn: Double
}

enum StartTrialWorld {
    static let ownerRecords = ["pmk", "reports", "rptBase", "rptCum", "led", "xch", "dayHist", "dloop", "cele", "celeN", "cashwatch", "msn",
                               "ach28", "ach28d", "ach28i", "pfH", "fundH", "fundHold", "ven", "pit", "tnd56", "taxLast", "taxEst", "taxLoss", "taxBill"]

    static func strip(_ s: inout GameState) {
        s.companies = []
        s.people = [:]
        s.messages = []
        s.statement = []
        s.netWorthHistory = []
        s.cashFlow = [:]
        s.loans = []
        s.leases = []
        s.holdings = Holdings()
        s.books = PlayerBooks()
        s.bills = PlayerBills()
        s.tax = PersonalTaxYear(raw: ["ytd": 0, "paid": 0, "wage": 0, "div": 0, "ytdDiv": 0, "bank": 0])
        for key in ownerRecords { s.rest[key] = nil }
        s.computerPlayerScope = .none
    }
}

public struct StartSimulationJob: @unchecked Sendable {
    public static let weeks = 26
    public static let seeds = 3
    var state: GameState
    var data: GameData
    var events: EventLibrary
    var marketing: MarketingTables
    var tradeID: String
    var cityID: String
    var size: Double
    var invest: Double
    var pick: NewCompanyPlan.Pick?
    var choices: SetupChoices
    var countryCode: String? = nil

    public func run() -> StartRuns {
        var out: [StartRuns.Run] = []
        var closeReturn = 0.0
        let salt: Int = tradeID.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        var bare = state
        StartTrialWorld.strip(&bare)
        for k in 0..<Self.seeds {
            var e = GameEngine(state: bare, data: data, events: events, marketing: marketing)
            var id = 0
            let seed: Int = state.seed &+ salt &+ 7919 &* (k + 1)
            let trade = tradeID, city = cityID, sz = size, cash = invest, place = pick, chosen = choices, country = countryCode
            e.update { s, d, ctx in
                s.random = DeterministicRandom(seed: seed)
                Ledger.move(&s, 20_000_000_000, why: "Trial run")
                guard case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: city, size: sz, countryCode: country, data: d, context: ctx) else { return }
                id = i
                s.cash = cash
                _ = CompanyAssembly.assemble(&s, data: d, companyID: i, pick: place, choices: chosen, mode: .firstRun)
            }
            guard id != 0, e.state.company(id) != nil else { continue }
            if k == 0 { closeReturn = e.windUpEstimate(companyID: id) }
            let cash0 = e.state.cash
            var path: [Double] = [cash0]
            var ranOut = false
            for _ in 0..<Self.weeks {
                for _ in 0..<7 {
                    e.nextDay()
                    for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
                }
                guard let co = e.state.company(id), co.status.isLive else { ranOut = true; break }
                path.append(e.state.cash)
            }
            let n = path.count - 1
            let window = min(8, n)
            let rate: Double = window > 0 ? (path[n] - path[n - window]) / Double(window) : 0
            let month: Double = (n >= 4 ? path[4] : path[n]) - cash0
            let lost: Bool = n >= 12 ? path[12] < cash0 : true
            out.append(StartRuns.Run(firstMonth: month, weeklyRate: ranOut ? min(rate, 0) : rate, lostMoneyAtWeek12: lost, ranOut: ranOut))
        }
        return StartRuns(runs: out, closeReturn: closeReturn)
    }
}

public struct StartEstimate: Equatable, Sendable {
    public enum Pill: String, Equatable, Sendable { case easier = "Easier to run", care = "Needs care", lowCost = "Low cost" }
    public enum Risk: String, Equatable, Sendable {
        case lower = "Lower", moderate = "Medium", high = "High"
        public var rank: Int { self == .lower ? 0 : self == .moderate ? 1 : 2 }
    }

    public var facts: StartFacts
    public var runsCount: Int
    public var paybackLow: Int?
    public var paybackHigh: Int?
    public var someNeverPayBack: Bool
    public var firstMonthLow: Double
    public var firstMonthHigh: Double
    public var closeReturn: Double
    public var risk: Risk
    public var pill: Pill
    public var riskLine: String

    public init(facts: StartFacts, runs: StartRuns) {
        self.facts = facts
        let rs = runs.runs
        runsCount = rs.count
        closeReturn = runs.closeReturn
        let paying = rs.filter { !$0.ranOut && $0.weeklyRate > 0 }.map { facts.payNow / $0.weeklyRate }.filter { $0.isFinite && $0 < 1_000_000 }
        paybackLow = paying.min().map { max(1, Int(saturating: $0.rounded(.down))) }
        paybackHigh = paying.max().map { max(1, Int(saturating: $0.rounded(.up))) }
        someNeverPayBack = paying.count < rs.count
        firstMonthLow = rs.map { $0.firstMonth }.min() ?? 0
        firstMonthHigh = rs.map { $0.firstMonth }.max() ?? 0
        let ranOut = rs.filter { $0.ranOut }.count
        let lost = rs.filter { $0.lostMoneyAtWeek12 }.count
        let never = rs.count - paying.count
        let level: Risk = rs.isEmpty || ranOut > 0 || lost * 3 >= rs.count * 2 ? .high : (lost == 0 && never == 0 ? .lower : .moderate)
        risk = level
        if rs.isEmpty {
            riskLine = "No trial run could be played for this business."
        } else if ranOut > 0 {
            riskLine = "Left alone, it ran out of money in \(ranOut) of \(rs.count) trial runs. It needs you to run it."
        } else if lost > 0 {
            riskLine = "Left alone, it was still losing money after 12 weeks in \(lost) of \(rs.count) trial runs."
        } else if never > 0 {
            riskLine = "Left alone, it did not earn back the start cost in \(never) of \(rs.count) trial runs."
        } else {
            riskLine = "Trial runs earned money, but your own results depend on price, place and how you run it."
        }
        if level == .lower && !facts.needsSkill { pill = .easier } else if facts.costTier == .small { pill = .lowCost } else { pill = .care }
    }

    public static let longestSuggestedWeeks = 260

    public static func suggestions(_ list: [StartEstimate], limit: Int = 3) -> [StartEstimate] {
        let worthwhile = list.filter { e in !e.someNeverPayBack && e.paybackHigh.map { $0 <= longestSuggestedWeeks } == true }
        return Array(ranked(worthwhile).prefix(limit))
    }

    public static func ranked(_ list: [StartEstimate]) -> [StartEstimate] {
        list.sorted { a, b in
            if a.risk.rank != b.risk.rank { return a.risk.rank < b.risk.rank }
            return (a.paybackHigh ?? Int.max) < (b.paybackHigh ?? Int.max)
        }
    }
}

public extension GameEngine {
    func startableRows(cityID: String? = nil) -> [TradePickerRow] {
        tradePickerRows(cityID: cityID).filter { r in
            guard r.blocked == nil, r.startUpCost != nil, let bd = data.catalog[r.tradeID] else { return false }
            return SpecialFamilies.isStartable(bd)
        }.sorted { ($0.startUpCost ?? 0) < ($1.startUpCost ?? 0) }
    }

    func startCostTiers(cityID: String? = nil) -> StartCostTiers {
        let costs: [Double] = startableRows(cityID: cityID).compactMap { $0.startUpCost }
        guard !costs.isEmpty else { return StartCostTiers(lowTop: 0, midTop: 0) }
        return StartCostTiers(lowTop: costs[(costs.count - 1) / 3], midTop: costs[(costs.count - 1) * 2 / 3])
    }

    func startFacts(tradeID: String, cityID: String? = nil) -> StartFacts? {
        let city = cityID ?? state.player.cityID
        guard let bd = data.catalog[tradeID], SpecialFamilies.isStartable(bd) else { return nil }
        let country = homeCountry
        let c: Country.City = country.cities.first { $0.id == city } ?? country.cities[0]
        let size = affordableStartSize(tradeID: tradeID, cityID: city) ?? CompanySetup.recommendedSize(bd, city: c)
        let choices = suggestedChoices(tradeID: tradeID, cityID: city, size: size)
        guard let plan = newCompanyPlan(tradeID: tradeID, cityID: city, size: size, choices: choices, withAlternatives: false),
              let monthly = monthlyFixedCostEstimate(tradeID: tradeID, cityID: city) else { return nil }
        let weekly = monthly.total / (52.0 / 12)
        let companyCash = max(0, plan.companyCashAfterSetup)
        let runway: Int? = weekly > 0 ? Int(saturating: (companyCash / weekly).rounded(.down)) : nil
        let est = plan.estimate
        return StartFacts(tradeID: tradeID, name: bd.name, family: bd.category, cityID: city, cityName: c.name, size: size, staffCount: monthly.staffCount,
                          startCost: plan.total, payNow: plan.intoCompany + est.shareCapital + est.registration + est.abroad, cashLeft: plan.accountsAfter,
                          companyCash: companyCash, weeklyCosts: weekly, runwayWeeks: runway, costTier: startCostTiers(cityID: city).budget(for: plan.total),
                          handsOff: bd.isHandsOff, needsSkill: bd.needsOwnerSkill, skillName: bd.skillName,
                          shortfall: max(plan.shortfall, plan.registrationShortfall), invest: plan.intoCompany)
    }

    func startJob(_ facts: StartFacts) -> StartSimulationJob {
        let choices: SetupChoices = suggestedChoices(tradeID: facts.tradeID, cityID: facts.cityID, size: facts.size)
        let plan: NewCompanyPlan? = newCompanyPlan(tradeID: facts.tradeID, cityID: facts.cityID, size: facts.size, choices: choices, withAlternatives: false)
        let pick: NewCompanyPlan.Pick? = plan.flatMap { p in p.options.indices.contains(p.standardIndex) ? NewCompanyPlan.Pick(listingIndex: p.options[p.standardIndex].index, buy: false) : nil }
        return StartSimulationJob(state: state, data: data, events: events, marketing: marketing, tradeID: facts.tradeID, cityID: facts.cityID, size: facts.size,
                                  invest: max(facts.invest, plan?.recommendedInvestment ?? 0), pick: pick, choices: choices)
    }

}
