import XCTest
import Foundation
import GameCore
@testable import Businesses
@testable import Simulation

final class EconomyReport: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }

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

    private func play(trade: String, country: String, seed: Int, weeks: Int, strategy: String) throws -> Run? {
        guard var e = try? GameEngine.newGame(countryCode: country, playerName: "Sim", seed: seed, story: .fresh, tradeID: trade, companyName: "Sim", tutorial: false) else { return nil }
        var worth: [Double] = []
        let start = e.dayHistory.netWorth.last ?? 0
        var revenue = 0.0, cards = 0
        var bankrupt: Int?
        for day in 0..<(weeks * 7) {
            e.ensureDayCard()
            if let c = e.pendingDecision, !c.options.isEmpty {
                cards += 1
                switch strategy {
                case "first": e.answerDecision(messageID: c.id, option: 0)
                case "random": e.answerDecision(messageID: c.id, option: (seed + day) % c.options.count)
                default: break
                }
            }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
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
        let seeds = Int(env["LEDGER_SEEDS"] ?? "") ?? 3
        let weeks = Int(env["LEDGER_WEEKS"] ?? "") ?? 26
        let strategies = (env["LEDGER_STRATS"] ?? "none,first").split(separator: ",").map(String.init)
        var lines: [String] = ["country,trade,seed,strategy,startWorth,w4,w13,w26,end,revenue,bankruptWeek,cards,level,debt"]
        for c in countries {
            let trades = GameEngine.startableTrades(countryCode: c).map { $0.id }
            for t in trades {
                for seed in 1...seeds {
                    for st in strategies {
                        guard let r = try play(trade: t, country: c, seed: seed, weeks: weeks, strategy: st) else { lines.append("\(c),\(t),\(seed),\(st),START_FAILED"); continue }
                        func at(_ i: Int) -> String { r.worth.count > i ? String(Int(r.worth[i])) : "" }
                        lines.append("\(c),\(t),\(seed),\(st),\(Int(r.startWorth)),\(at(3)),\(at(12)),\(at(25)),\(Int(r.worth.last ?? 0)),\(Int(r.revenue)),\(r.bankruptWeek.map(String.init) ?? ""),\(r.cards),\(r.level),\(Int(r.debt))")
                    }
                }
            }
        }
        let path = env["LEDGER_OUT"] ?? "/tmp/ledger-econ.csv"
        try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
        print("ECON written \(lines.count - 1) runs to \(path)")
    }
}
