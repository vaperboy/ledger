import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class MoneyConservationTests: XCTestCase {
    private struct Plan {
        var country: String
        var trade: String
        var second: String
        var seed: Int
    }

    private struct Books {
        var week: Int
        var cash: Double
        var statement: [StatementLine]
        var ledgers: [Int: [Int: Double]]
        var worth: NetWorth

        init(_ e: GameEngine) {
            week = e.state.week
            cash = e.state.cash
            statement = e.state.statement
            var l: [Int: [Int: Double]] = [:]
            for co in e.state.companies {
                l[co.id] = [e.state.week - 1: MoneyConservationTests.ledgerWeek(co, week: e.state.week - 1), e.state.week: MoneyConservationTests.ledgerWeek(co, week: e.state.week)]
            }
            ledgers = l
            worth = e.netWorth
        }

        var valued: Double { worth.companies + worth.crypto + worth.funds + worth.exchange + worth.luxury + worth.heldInBids }
    }

    private struct Tally {
        var days = 0
        var unbalancedDays: [String] = []
        var unmatchedDays: [String] = []
        var unmatched = 0.0
        var dayResults = 0.0
    }

    static func ledgerWeek(_ co: Company, week: Int) -> Double {
        co.value(CompanyKey.ledger)["w\(week)"].array.reduce(0) { $0 + $1[0].double }
    }

    private func fresh(_ after: [StatementLine], since before: [StatementLine]) -> [StatementLine] {
        if before.isEmpty { return after }
        for n in 0..<after.count {
            let k = min(8, before.count, after.count - n)
            if Array(after[n..<(n + k)]) == Array(before[0..<k]) { return Array(after.prefix(n)) }
        }
        return after
    }

    private func posted(_ a: Books, _ b: Books) -> (amount: Double, lines: Int) {
        let lines = fresh(b.statement, since: a.statement)
        var total = lines.reduce(0) { $0 + $1.amount }
        for (id, weeks) in b.ledgers {
            for w in a.week...b.week { total += (weeks[w] ?? 0) - (a.ledgers[id]?[w] ?? 0) }
        }
        return (total, lines.count)
    }

    private func play(_ p: Plan) throws -> (start: Books, end: Books, tally: Tally) {
        var e = try GameEngine.newGame(countryCode: p.country, playerName: "Sim", seed: p.seed, story: .fresh, tradeID: p.trade, companyName: "Sim", tutorial: false)
        let start = Books(e)
        var t = Tally()
        var before = start
        var answered = 0
        for day in 0..<(52 * 7) {
            e.ensureDayCard()
            if let c = e.pendingDecision, !c.options.isEmpty {
                if answered % 2 == 0 { e.answerDecision(messageID: c.id, option: 0) } else { e.deferDecision(messageID: c.id) }
                answered += 1
            }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            if day == 10 * 7 {
                e.update { s, _, _ in Ledger.move(&s, .me, 40_000_000, why: "Test funds") }
                if case .success(let id) = e.startCompany(tradeID: p.second, cityID: e.state.player.cityID) { _ = e.quickSetup(companyID: id) }
            }
            let out = e.nextDay()
            let after = Books(e)
            let (amount, lines) = posted(before, after)
            let moved = after.cash - before.cash + (after.worth.heldInBids - before.worth.heldInBids)
            let label = "\(p.trade) \(p.country) week \(e.state.week) day \(e.state.day)"
            if !Ledger.gaps(e.state).isEmpty { t.unbalancedDays.append("\(label): \(Ledger.gaps(e.state))") }
            if abs(moved - amount) > 1 + 0.5 * Double(lines) {
                t.unmatchedDays.append("\(label): cash moved \(Int(moved)), ledger lines \(Int(amount))")
                t.unmatched += abs(moved - amount)
            }
            t.dayResults += amount
            t.days += 1
            before = after
            if out.gameOver || e.state.isGameOver { break }
        }
        return (start, before, t)
    }

    private let plans: [Plan] = [
        Plan(country: "UK", trade: "cafe", second: "barber", seed: 11),
        Plan(country: "NO", trade: "bakery", second: "handy", seed: 23),
        Plan(country: "US", trade: "cleaning", second: "kiosk", seed: 37),
        Plan(country: "DE", trade: "foodtruck", second: "photo", seed: 41),
    ]

    func testEveryMoneyChangeIsMatchedByLedgerLinesForAYear() throws {
        for p in plans {
            let (start, end, t) = try play(p)
            XCTAssertGreaterThan(t.days, 7 * 8, "\(p.trade) \(p.country) ran")
            XCTAssertEqual(t.unbalancedDays, [], "\(p.trade) \(p.country): the books balance every day")
            XCTAssertEqual(t.unmatchedDays.count, 0, "\(p.trade) \(p.country): \(t.unmatchedDays.count) of \(t.days) days, \(Int(t.unmatched)) unmatched; first: \(t.unmatchedDays.prefix(5))")
            let worthChange = end.worth.total - start.worth.total
            let explained = worthChange - (end.valued - start.valued) + (end.worth.debt - start.worth.debt) + (end.worth.pendingTax - start.worth.pendingTax)
            XCTAssertEqual(t.dayResults, explained, accuracy: 1 + 0.01 * Double(t.days),
                           "\(p.trade) \(p.country): day results \(Int(t.dayResults)) against net worth change \(Int(worthChange)) less valued items, debt and tax")
        }
    }
}
