import XCTest
import Foundation
import GameCore
@testable import Businesses
@testable import Simulation

final class EconomyReport: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var horizon: Int { Int(env["LEDGER_HORIZON"] ?? "") ?? 28 }
    private var futures: Int { Int(env["LEDGER_FUTURES"] ?? "") ?? 2 }

    private struct Run {
        var trade: String
        var country: String
        var seed: Int
        var strategy: String
        var startWorth: Double
        var worth: [Double]
        var revenue: Double
        var bankruptWeek: Int?
        var cards: Int
        var level: Int
        var debt: Double
    }

    private struct CardProbe {
        var kind: String
        var day: Int
        var outcomes: [[Double]]
        var none: [Double]
    }

    private func ahead(_ start: GameEngine, option: Int?, card: Int, future: Int) -> Double {
        var e = start
        if let option { e.answerDecision(messageID: card, option: option) } else { e.deferDecision(messageID: card) }
        e.update { s, _, _ in s.random = DeterministicRandom(seed: s.seed &* 7919 &+ future &* 104_729 &+ s.week * 7 + s.day) }
        for _ in 0..<horizon {
            e.ensureDayCard()
            if let c = e.pendingDecision, !c.options.isEmpty { e.deferDecision(messageID: c.id) }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            let r = e.nextDay()
            if r.gameOver || e.state.isGameOver { break }
        }
        return e.netWorth.total
    }

    private func probe(_ e: GameEngine, _ c: Message) -> CardProbe {
        var outcomes: [[Double]] = []
        for o in c.options.indices { outcomes.append((0..<futures).map { ahead(e, option: o, card: c.id, future: $0) }) }
        let none: [Double] = (0..<futures).map { ahead(e, option: nil, card: c.id, future: $0) }
        let kind: String = c.actionID.isEmpty ? c.str("ev") : c.actionID
        return CardProbe(kind: kind.isEmpty ? "untyped" : kind, day: e.state.week * 7 + e.state.day, outcomes: outcomes, none: none)
    }

    private func hire(_ e: inout GameEngine, companyID: Int, role: String) {
        let cands = e.searchWorkers(companyID: companyID, role: role, mode: .ads)
        guard !cands.isEmpty else { return }
        let p = Hiring.bestValue(cands)
        let post = HirePost.worker(role: role)
        guard var offer = e.hearTheirAsk(post: post, companyID: companyID, personID: p.id) else { return }
        for _ in 0..<4 {
            switch e.hireOffer(post: post, companyID: companyID, personID: p.id, monthlyWage: offer) {
            case .countered(let a, _): offer = a
            default: return
            }
        }
    }

    private func tend(_ e: inout GameEngine, levers: String, busyWeeks: inout Int) {
        guard let co = e.state.companies.first, co.status == .open else { return }
        let id = co.id
        let util = co.lastWeek.utilization
        busyWeeks = co.lastWeek.demand >= co.lastWeek.capacity * 1.4 ? busyWeeks + 1 : 0
        if levers.contains("p"), util >= 0.95, co.priceLevel < 1 { _ = e.setPriceLevel(companyID: id, level: co.priceLevel + 0.5) }
        else if levers.contains("p"), util < 0.6, co.priceLevel > 0 { _ = e.setPriceLevel(companyID: id, level: co.priceLevel - 0.5) }
        if levers.contains("s"), co.int(CompanyKey.stockPolicy, 1) != 2 { e.setStockPolicy(companyID: id, level: 2) }
        let profitable = (co.monthlyHistory.last?.profit ?? 0) > 0
        if levers.contains("h"), busyWeeks >= 2, profitable, let bd = e.data.catalog[co.type],
           let neck = CapacityModel.compute(co, bd, World(state: e.state, data: e.data)).bottleneck, neck.kind == .staff, neck.key.hasPrefix("role:") {
            hire(&e, companyID: id, role: String(neck.key.dropFirst(5)))
            busyWeeks = 0
        }
        if levers.contains("a"), let ch = e.marketing.channels["google"], ch.budgetOptions.count > 1 {
            let want = co.cash > ch.budgetOptions[1] * 12 ? ch.budgetOptions[1] : 0
            if (co.value(CompanyKey.marketing)["google"]["b"].double > 0) != (want > 0) { _ = e.setCampaign(companyID: id, channel: "google", weeklyBudget: want) }
        }
    }

    private func play(trade: String, country: String, seed: Int, weeks: Int, strategy: String, probes: inout [CardProbe]) throws -> Run? {
        guard var e = try? GameEngine.newGame(countryCode: country, playerName: "Sim", seed: seed, story: .fresh, tradeID: trade, companyName: "Sim", tutorial: false) else { return nil }
        var worth: [Double] = []
        let start = e.dayHistory.netWorth.last ?? 0
        var revenue = 0.0, cards = 0
        var bankrupt: Int?
        var seen: Set<Int> = []
        var busyWeeks = 0
        for day in 0..<(weeks * 7) {
            e.ensureDayCard()
            if let c = e.pendingDecision, !c.options.isEmpty, !seen.contains(c.id) {
                seen.insert(c.id)
                cards += 1
                switch strategy {
                case "first": e.answerDecision(messageID: c.id, option: 0)
                case "random": e.answerDecision(messageID: c.id, option: (seed + day) % c.options.count)
                case "best", "probe":
                    let p = probe(e, c)
                    if strategy == "probe" { probes.append(p) }
                    let means: [Double] = p.outcomes.map { $0.reduce(0, +) / Double(max(1, $0.count)) }
                    let none: Double = p.none.reduce(0, +) / Double(max(1, p.none.count))
                    if let best = means.indices.max(by: { means[$0] < means[$1] }), means[best] > none { e.answerDecision(messageID: c.id, option: best) }
                    else { e.deferDecision(messageID: c.id) }
                default: e.deferDecision(messageID: c.id)
                }
            }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            if strategy.hasPrefix("tend"), day % 7 == 0, day > 0 { tend(&e, levers: strategy == "tend" ? "pa" : String(strategy.dropFirst(4)), busyWeeks: &busyWeeks) }
            let r = e.nextDay()
            revenue += e.dayResult?.revenue ?? 0
            if r.completedWeek { worth.append(e.dayHistory.netWorth.last ?? 0) }
            if r.gameOver || e.state.isGameOver { bankrupt = e.state.week; break }
        }
        return Run(trade: trade, country: country, seed: seed, strategy: strategy, startWorth: start, worth: worth, revenue: revenue, bankruptWeek: bankrupt,
                   cards: cards, level: e.playerLevel.level, debt: e.state.loans.reduce(0) { $0 + $1.balance })
    }

    func testReport() throws {
        try XCTSkipUnless(env["LEDGER_ECON"] != nil, "set LEDGER_ECON=1")
        let countries = (env["LEDGER_COUNTRIES"] ?? "UK,NO,US").split(separator: ",").map(String.init)
        let only: Set<String> = Set((env["LEDGER_TRADES"] ?? "").split(separator: ",").map(String.init))
        let seeds = Int(env["LEDGER_SEEDS"] ?? "") ?? 3
        let weeks = Int(env["LEDGER_WEEKS"] ?? "") ?? 26
        let strategies = (env["LEDGER_STRATS"] ?? "none,first").split(separator: ",").map(String.init)
        var lines: [String] = ["country,trade,seed,strategy,startWorth,w4,w13,w26,end,revenue,bankruptWeek,cards,level,debt"]
        var cardLines: [String] = ["country,trade,seed,day,kind,options,none,outcomes"]
        for c in countries {
            let trades = GameEngine.startableTrades(countryCode: c).map { $0.id }.filter { only.isEmpty || only.contains($0) }
            for t in trades {
                for seed in 1...seeds {
                    for st in strategies {
                        var probes: [CardProbe] = []
                        guard let r = try play(trade: t, country: c, seed: seed, weeks: weeks, strategy: st, probes: &probes) else { lines.append("\(c),\(t),\(seed),\(st),START_FAILED"); continue }
                        func at(_ i: Int) -> String { r.worth.count > i ? String(Int(r.worth[i])) : "" }
                        lines.append("\(c),\(t),\(seed),\(st),\(Int(r.startWorth)),\(at(3)),\(at(12)),\(at(25)),\(Int(r.worth.last ?? 0)),\(Int(r.revenue)),\(r.bankruptWeek.map(String.init) ?? ""),\(r.cards),\(r.level),\(Int(r.debt))")
                        for p in probes {
                            let outs: String = p.outcomes.map { $0.map { String(Int($0)) }.joined(separator: "/") }.joined(separator: " ")
                            cardLines.append("\(c),\(t),\(seed),\(p.day),\(p.kind),\(p.outcomes.count),\(p.none.map { String(Int($0)) }.joined(separator: "/")),\(outs)")
                        }
                    }
                }
            }
        }
        let path = env["LEDGER_OUT"] ?? "/tmp/ledger-econ.csv"
        try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
        if cardLines.count > 1 { try cardLines.joined(separator: "\n").write(toFile: path + ".cards.csv", atomically: true, encoding: .utf8) }
        print("ECON written \(lines.count - 1) runs to \(path)")
    }
}
