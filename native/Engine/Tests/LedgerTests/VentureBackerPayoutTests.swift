import XCTest
import GameCore
import Finance
import Businesses
import Ventures
@testable import Simulation

final class VentureBackerPayoutTests: XCTestCase {
    private let anna = OwnerRef.player("cp-NO-1")
    private let label = "Profit share to backers of Harbour Bakery"

    private func converted() throws -> (engine: GameEngine, companyID: Int, ventureID: VentureID, pitchID: Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5, computerPlayers: .full)
        e.update { s, d, _ in
            PlayerMarketWeek.run(&s, data: d)
            Ledger.move(&s, 50_000_000, why: "Test funds")
        }
        let builder = e.pitchBuilder(cityID: nil)
        let trade = try XCTUnwrap(builder.trades.first)
        XCTAssertTrue(e.startPitch(name: "Harbour Bakery", style: .sampleBox, goal: builder.leastGoal * 5, deadlineWeeks: 8, tradeID: trade.id, cityID: builder.cityID).isDone)
        let pitch = try XCTUnwrap(e.state.pitchWorld.pitches.last)
        XCTAssertTrue(e.backPitch(pitchID: pitch.id, amount: pitch.goal * 0.2).isDone)
        e.update { s, _, _ in
            var pitches = s.pitchWorld
            var market = s.marketWorld
            guard let current = pitches.pitch(pitch.id), case .success(let outcome) = PitchRules.back(pitch: current, owner: self.anna, amount: pitch.goal * 0.65, week: s.week, leastBacking: 1) else { return XCTFail("backing") }
            pitches.replace(outcome.pitch)
            s.applyPitchPayments(outcome.payments, name: pitch.name, world: &pitches, market: &market)
            s.pitchWorld = pitches
            s.marketWorld = market
        }
        let result = e.convertPitch(pitchID: pitch.id)
        XCTAssertTrue(result.isDone, result.words)
        let done = try XCTUnwrap(e.state.pitchWorld.pitch(pitch.id))
        return (e, try XCTUnwrap(done.companyID), VentureID(rawValue: try XCTUnwrap(done.ventureID)), pitch.id)
    }

    private func settle(_ e: inout GameEngine, _ companyID: Int, profit: Double) {
        e.update { s, _, _ in VentureBackerPayoutWeek.settle(&s, companyID: companyID, profit: profit) }
    }

    private func totalMoney(_ e: GameEngine) -> Double {
        let s = e.state
        return s.cash + s.marketWorld.computerCash.values.reduce(0, +) + s.pitchWorld.pitches.reduce(0) { $0 + $1.held } + s.ventureWorld.ventures.reduce(0) { $0 + $1.cash } + s.pitchWorld.spentOnPitches
    }

    func testAProfitWeekPaysEachBackerHisShareInWholeUnitsWithAStatementLine() throws {
        var (e, companyID, ventureID, _) = try converted()
        let venture = try XCTUnwrap(e.state.ventureWorld.venture(ventureID))
        let annaBefore = e.state.marketWorld.computerCash["cp-NO-1"] ?? 0
        let cash = e.state.cash
        let total = totalMoney(e)
        let worth = e.netWorth.total
        settle(&e, companyID, profit: 10_000.7)
        let expected = (10_000.0 * Double(venture.capTable.shares(of: anna)) / Double(venture.capTable.totalShares)).rounded(.down)
        let paid = (e.state.marketWorld.computerCash["cp-NO-1"] ?? 0) - annaBefore
        XCTAssertEqual(paid, expected, accuracy: 1)
        XCTAssertEqual(paid, paid.rounded())
        XCTAssertGreaterThan(paid, 0)
        XCTAssertEqual(e.state.cash, cash - paid, accuracy: 0.001)
        let line = try XCTUnwrap(e.state.statement.first)
        XCTAssertEqual(line.label, label)
        XCTAssertEqual(line.amount, -paid, accuracy: 0.001)
        XCTAssertEqual(totalMoney(e), total, accuracy: 0.001)
        XCTAssertEqual(e.netWorth.total, worth - paid, accuracy: 1)
        let record = try XCTUnwrap(e.state.ventureWorld.venture(ventureID)?.backerPayout)
        XCTAssertEqual(record.profit, 10_000)
        XCTAssertEqual(record.paid, paid, accuracy: 0.001)
        XCTAssertEqual(record.paidToDate, paid, accuracy: 0.001)
        settle(&e, companyID, profit: 4_000)
        XCTAssertGreaterThan(try XCTUnwrap(e.state.ventureWorld.venture(ventureID)?.backerPayout).paidToDate, paid)
    }

    func testALossWeekPaysNothingAndLeavesNoStatementLine() throws {
        var (e, companyID, ventureID, _) = try converted()
        let cash = e.state.cash
        let computers = e.state.marketWorld.computerCash
        let lines = e.state.statement.count
        settle(&e, companyID, profit: -2_500)
        settle(&e, companyID, profit: 0)
        settle(&e, companyID, profit: 0.9)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.state.marketWorld.computerCash, computers)
        XCTAssertEqual(e.state.statement.count, lines)
        let record = try XCTUnwrap(e.state.ventureWorld.venture(ventureID)?.backerPayout)
        XCTAssertEqual(record.profit, 0)
        XCTAssertTrue(record.lines.isEmpty)
        XCTAssertEqual(record.paidToDate, 0)
    }

    func testNothingIsPaidWhenTheAccountCannotCoverIt() throws {
        var (e, companyID, ventureID, _) = try converted()
        e.update { s, _, _ in Ledger.set(&s, to: 5) }
        let computers = e.state.marketWorld.computerCash
        settle(&e, companyID, profit: 50_000)
        XCTAssertEqual(e.state.cash, 5)
        XCTAssertEqual(e.state.marketWorld.computerCash, computers)
        XCTAssertEqual(try XCTUnwrap(e.state.ventureWorld.venture(ventureID)?.backerPayout).paid, 0)
    }

    func testTheRefundPathStillRefundsInFullWithNoProfitShare() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5, computerPlayers: .full)
        e.update { s, d, _ in
            PlayerMarketWeek.run(&s, data: d)
            Ledger.move(&s, 50_000_000, why: "Test funds")
        }
        let builder = e.pitchBuilder(cityID: nil)
        let trade = try XCTUnwrap(builder.trades.first)
        XCTAssertTrue(e.startPitch(name: "Harbour Bakery", style: .sampleBox, goal: builder.leastGoal * 5, deadlineWeeks: 8, tradeID: trade.id, cityID: builder.cityID).isDone)
        let id = try XCTUnwrap(e.state.pitchWorld.pitches.last).id
        XCTAssertTrue(e.backPitch(pitchID: id, amount: builder.leastGoal).isDone)
        let total = totalMoney(e)
        XCTAssertTrue(e.withdrawPitch(pitchID: id).isDone)
        XCTAssertEqual(e.state.statement.first?.label, "Refund from Harbour Bakery: pitch withdrawn")
        XCTAssertEqual(totalMoney(e), total, accuracy: 0.001)
        XCTAssertFalse(e.state.statement.contains { $0.label == label })
        XCTAssertTrue(e.state.ventureWorld.ventures.allSatisfy { $0.backerPayout == nil })
    }

    func testTheCompanyWeekPaysBackersExactlyWhatItsOwnWeeklyProfitSays() throws {
        var (e, companyID, ventureID, _) = try converted()
        let slot = GameCalendar.slot(ofCompany: companyID)
        let annaBefore = e.state.marketWorld.computerCash["cp-NO-1"] ?? 0
        let total = totalMoney(e)
        e.update { s, _, _ in s.transient.simulatingWeek = true }
        e.runCompanyModels(day: slot)
        let index = try XCTUnwrap(e.state.companyIndex(companyID))
        let profit = e.state.companies[index].activity.estimatedProfit(.week)
        let record = try XCTUnwrap(e.state.ventureWorld.venture(ventureID)?.backerPayout)
        let paid = (e.state.marketWorld.computerCash["cp-NO-1"] ?? 0) - annaBefore
        XCTAssertEqual(record.paid, paid, accuracy: 0.001)
        if profit < 1 {
            XCTAssertEqual(paid, 0)
            XCTAssertEqual(record.profit, 0)
        } else {
            XCTAssertEqual(record.profit, profit.rounded(.down))
            XCTAssertGreaterThan(paid, 0)
        }
        XCTAssertGreaterThanOrEqual(total - totalMoney(e), 0)
    }

    func testTheVenturePageSaysInPlainWordsWhatBackersGot() throws {
        var (e, companyID, ventureID, _) = try converted()
        XCTAssertEqual(e.venturePage(ventureID.rawValue)?.payoutWords, "Backers get their share of the profit every week the company makes one.")
        settle(&e, companyID, profit: 10_000)
        let words = try XCTUnwrap(e.venturePage(ventureID.rawValue)?.payoutWords)
        XCTAssertTrue(words.hasPrefix("Last week made"), words)
        XCTAssertTrue(words.contains("Backers got"), words)
        settle(&e, companyID, profit: -1)
        XCTAssertEqual(e.venturePage(ventureID.rawValue)?.payoutWords, "Last week made no profit, so nothing went to backers.")
    }

    func testThePayoutRecordSurvivesASaveAndOldSavesWithoutItStillLoad() throws {
        var (e, companyID, ventureID, _) = try converted()
        settle(&e, companyID, profit: 8_000)
        let back = try JSONDecoder().decode(GameState.self, from: try JSONEncoder().encode(e.state))
        XCTAssertEqual(back.ventureWorld, e.state.ventureWorld)
        XCTAssertNotNil(back.ventureWorld.venture(ventureID)?.backerPayout)
        var plain = try XCTUnwrap(e.state.ventureWorld.venture(ventureID))
        plain.backerPayout = nil
        let data = try JSONEncoder().encode(plain)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("backerPayout"))
        XCTAssertNil(try JSONDecoder().decode(Venture.self, from: data).backerPayout)
    }

    func testTwoYearsOfProfitAndLossWeeksKeepEveryUnitOfMoneyAndNetWorthConsistent() throws {
        var (e, companyID, ventureID, _) = try converted()
        let startTotal = totalMoney(e)
        var paidSum = 0.0
        for week in 1...104 {
            e.update { s, d, c in
                s.week += 1
                VentureWorldWeek.run(&s, data: d, currency: c.homeCurrency(s), context: c)
            }
            let before = e.state.cash
            let worth = e.netWorth.total
            let profit = week % 4 == 0 ? -1_500.0 : Double((week * 937) % 9_000) + 0.55
            settle(&e, companyID, profit: profit)
            let paid = before - e.state.cash
            paidSum += paid
            XCTAssertGreaterThanOrEqual(paid, 0)
            XCTAssertEqual(paid, paid.rounded())
            if profit <= 0 { XCTAssertEqual(paid, 0) }
            XCTAssertEqual(e.netWorth.total, worth - paid, accuracy: 1, "week \(week)")
            XCTAssertEqual(totalMoney(e), startTotal, accuracy: 1, "week \(week)")
        }
        XCTAssertGreaterThan(paidSum, 0)
        XCTAssertEqual(try XCTUnwrap(e.state.ventureWorld.venture(ventureID)?.backerPayout).paidToDate, paidSum, accuracy: 0.01)
        XCTAssertTrue(e.state.statement.allSatisfy { !$0.label.isEmpty })
    }
}
