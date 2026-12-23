import XCTest
import GameCore
import Finance
import Simulation
@testable import Businesses

final class OneAccountCashWarningTests: XCTestCase {
    private func threeCafes(seed: Int) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 300_000_000, why: "Test funds") }
        var ids: [Int] = []
        for _ in 0..<3 {
            guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("start") }
            ids.append(id)
            let cands = try XCTUnwrap(e.searchManagers(companyID: id))
            XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.3), .ok)
        }
        e.update { s, _, _ in
            s.loans = []
            for id in ids {
                guard let i = s.companyIndex(id) else { continue }
                s.companies[i].status = .open
                s.companies[i].lastWeek = WeekResult(raw: ["rev": 10_000])
            }
        }
        return (e, ids)
    }

    private func setCash(_ e: inout GameEngine, _ value: Double) {
        e.update { s, _, _ in Ledger.move(&s, value - s.cash, why: "Test funds") }
    }

    private func week(_ e: inout GameEngine, _ ids: [Int], sales: [Double], wages: [Double]) {
        e.update { s, data, _ in
            s.week += 1
            var net = 0.0
            for (k, id) in ids.enumerated() {
                guard let i = s.companyIndex(id) else { continue }
                var a = s.companies[i].activity
                a.add("rev", sales[k]); a.add("wages", wages[k])
                s.companies[i].activity = a
                net += sales[k] - wages[k]
            }
            Ledger.move(&s, net, why: "Trading")
            ManagerModel.watchWeekly(&s, data: data)
        }
    }

    private func warnings(_ e: GameEngine) -> [Message] {
        e.state.messages.filter { $0.actionID == "emg37" && $0.value("data")["kind"].string == "cash" }
    }

    func testThreeBusinessesAndAFallingAccountRaiseExactlyOneWarningForNoBusiness() throws {
        var (e, ids) = try threeCafes(seed: 81)
        setCash(&e, 1_200_000)
        for _ in 0..<12 { week(&e, ids, sales: [10_000, 10_000, 10_000], wages: [40_000, 60_000, 30_000]) }
        let list = warnings(e)
        XCTAssertEqual(list.count, 1)
        let m = try XCTUnwrap(list.first)
        XCTAssertEqual(m.companyID, 0)
        XCTAssertEqual(m.title, "Your cash is running low")
        for id in ids { XCTAssertFalse(m.title.contains(try XCTUnwrap(e.state.company(id)).name)) }
        XCTAssertTrue(m.body.contains(try XCTUnwrap(e.state.company(ids[1])).name), m.body)
    }

    func testABigOneOffPurchaseWithHealthyIncomeRaisesNoWarning() throws {
        var (e, ids) = try threeCafes(seed: 82)
        setCash(&e, 5_000_000)
        for _ in 0..<5 { week(&e, ids, sales: [50_000, 50_000, 50_000], wages: [30_000, 30_000, 30_000]) }
        for what in ["Production machine", "Bought a building", "Invested in a fund", "Loan repaid", "Annual tax: balance collected"] {
            setCash(&e, 3_000_000)
            e.update { s, _, _ in
                Payments.playerPays(&s, 2_990_000, label: what)
                if let i = s.companyIndex(ids[0]) { var a = s.companies[i].activity; a.add("oth", 900_000); s.companies[i].activity = a }
            }
            week(&e, ids, sales: [50_000, 50_000, 50_000], wages: [30_000, 30_000, 30_000])
            XCTAssertTrue(warnings(e).isEmpty, what)
            for _ in 0..<2 { week(&e, ids, sales: [50_000, 50_000, 50_000], wages: [30_000, 30_000, 30_000]) }
        }
        XCTAssertTrue(warnings(e).isEmpty)
    }

    private func advertise(_ e: inout GameEngine, _ id: Int, _ budget: Double) {
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].set(CompanyKey.marketing, .object(["meta": .object(["b": .number(budget), "since": 0])])) }
        }
    }

    private func drain(_ e: inout GameEngine, _ ids: [Int], cash: Double, weeks: Int) {
        setCash(&e, cash)
        for _ in 0..<weeks { week(&e, ids, sales: [10_000, 10_000, 50_000], wages: [40_000, 60_000, 30_000]) }
    }

    func testTaxNotYetPaidCountsAgainstTheCash() throws {
        var (e, ids) = try threeCafes(seed: 87)
        for _ in 0..<5 { week(&e, ids, sales: [10_000, 10_000, 10_000], wages: [20_000, 20_000, 20_000]) }
        setCash(&e, 300_000)
        let before = try XCTUnwrap(CashWatch.outlook(e.state, data: e.data))
        XCTAssertGreaterThan(before.weeksLeft, CashWatch.recoveredAtWeeks)
        e.update { s, _, _ in TaxBills.accrue(&s, 250_000 - TaxBills.owed(s)) }
        let after = try XCTUnwrap(CashWatch.outlook(e.state, data: e.data))
        XCTAssertEqual(after.taxDue, 250_000, accuracy: 1)
        XCTAssertLessThan(after.weeksLeft, CashWatch.warnBelowWeeks)
        week(&e, ids, sales: [10_000, 10_000, 10_000], wages: [20_000, 20_000, 20_000])
        XCTAssertTrue(try XCTUnwrap(warnings(e).first).body.contains("owed in tax"))
    }

    func testATaxBillBiggerThanTheCashIsSaidPlainly() throws {
        var (e, ids) = try threeCafes(seed: 88)
        for _ in 0..<5 { week(&e, ids, sales: [10_000, 10_000, 10_000], wages: [20_000, 20_000, 20_000]) }
        setCash(&e, 300_000)
        e.update { s, _, _ in TaxBills.accrue(&s, 900_000 - TaxBills.owed(s)) }
        week(&e, ids, sales: [10_000, 10_000, 10_000], wages: [20_000, 20_000, 20_000])
        let body = try XCTUnwrap(warnings(e).first).body
        XCTAssertTrue(body.contains("in tax, more than you have"), body)
    }

    func testNoMarketingChoiceWhenNothingIsSpent() throws {
        var (e, ids) = try threeCafes(seed: 83)
        drain(&e, ids, cash: 600_000, weeks: 7)
        let m = try XCTUnwrap(warnings(e).first)
        XCTAssertEqual(m.options.map { $0["l"].string }, ["Borrow from the bank", "Wait and watch"])
    }

    func testStoppingMarketingStopsItOnlyWhereMoneyIsLost() throws {
        var (e, ids) = try threeCafes(seed: 84)
        for id in ids { advertise(&e, id, 2_000) }
        drain(&e, ids, cash: 600_000, weeks: 7)
        let m = try XCTUnwrap(warnings(e).first)
        XCTAssertEqual(m.options[0]["l"].string, "Stop marketing where money is lost")
        XCTAssertTrue(m.options[0]["d"].string.contains(e.homeCurrency.amount(4_000)), m.options[0]["d"].string)
        XCTAssertTrue(e.answerDecision(messageID: m.id, option: 0).applied)
        for (k, id) in ids.enumerated() {
            XCTAssertEqual(try XCTUnwrap(e.state.company(id)).value(CompanyKey.marketing).object.isEmpty, k < 2)
        }
    }

    func testBorrowingOpensTheBankOrIsGreyedWithTheReason() throws {
        var (e, ids) = try threeCafes(seed: 85)
        drain(&e, ids, cash: 600_000, weeks: 7)
        let m = try XCTUnwrap(warnings(e).first)
        var refused = e
        refused.update { s, _, _ in Banking.recordBankruptcy(&s) }
        XCTAssertNotNil(refused.refusal(messageID: m.id, option: 0))
        XCTAssertFalse(refused.answer(messageID: m.id, option: 0))
        XCTAssertNil(e.refusal(messageID: m.id, option: 0))
        let answer = e.answerDecision(messageID: m.id, option: 0)
        XCTAssertTrue(answer.applied)
        XCTAssertEqual(answer.link?.app, "bank")
    }

    func testOneWarningPerCrunchAndAgainOnlyWhenClearlyWorseAfterFourWeeks() throws {
        var (e, ids) = try threeCafes(seed: 86)
        drain(&e, ids, cash: 600_000, weeks: 7)
        let first = try XCTUnwrap(warnings(e).first)
        XCTAssertTrue(e.answer(messageID: first.id, option: first.options.count - 1))
        for later in 1...4 {
            setCash(&e, 120_000)
            week(&e, ids, sales: [10_000, 10_000, 50_000], wages: [40_000, 60_000, 30_000])
            XCTAssertEqual(warnings(e).count, later < 4 ? 1 : 2, "\(later) weeks later")
        }
    }

    func testOldSavedCashEmergenciesCollapseIntoOneThatCanBeAnswered() throws {
        var (e, ids) = try threeCafes(seed: 87)
        e.update { s, _, _ in
            for id in ids {
                s.postEvent(kind: "ask", from: "Manager", title: "Cash is running out at X", body: "old", companyID: id, tone: "bad", status: "open",
                            options: [.option("Stop all marketing"), .option("Wait and watch")], action: "emg37", data: .object(["kind": "cash"]), expiresWeek: s.week + 2)
            }
        }
        var loaded = GameEngine(state: e.state, data: e.data, events: e.events, marketing: e.marketing)
        XCTAssertEqual(warnings(loaded).count, 1)
        let m = try XCTUnwrap(warnings(loaded).first)
        XCTAssertEqual(m.title, "Your cash is running low")
        XCTAssertEqual(m.companyID, 0)
        XCTAssertEqual(loaded.state.eventQueue.filter { $0.eventID == "emg37.cash" }.count, 1)
        XCTAssertTrue(loaded.answer(messageID: m.id, option: m.options.count - 1))
        XCTAssertEqual(warnings(loaded).filter { $0.status == "open" }.count, 0)
    }
}
