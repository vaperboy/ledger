import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class LoanFlowTests: XCTestCase {
    private func world(seed: Int = 21, loanAmount: Double = 150_000) throws -> (GameEngine, Int, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 400_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else {
            XCTFail("start"); throw SetupFailure("no company")
        }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        for _ in 0..<12 { _ = e.nextDay() }
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: loanAmount, termMonths: 36), .ok)
        let loanID = try XCTUnwrap(e.state.loans.last).id
        return (e, id, loanID)
    }

    private func installments(_ e: GameEngine, _ id: Int) -> [Double] {
        e.state.statement.filter { $0.label.hasPrefix("Loan payment") }.map { -$0.amount }
    }

    func testStartUpLoanKeepsItsOriginalAmount() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        let rec = try XCTUnwrap(e.loanRecords().first { $0.kind == "start" })
        XCTAssertGreaterThanOrEqual(rec.principal, rec.balance)
    }

    func testEarlyInstalmentIsNotChargedAgainAtMonthEnd() throws {
        var (e, id, loanID) = try world()
        var control = e
        let rec = try XCTUnwrap(e.loanRecords().first { $0.id == loanID })
        XCTAssertFalse(rec.thisMonthSettled)
        guard case .paid(let paid) = e.payLoanInstalmentNow(loanID: loanID) else { return XCTFail("early payment") }
        XCTAssertEqual(paid, rec.instalment, accuracy: 1, "what is shown is what is taken")
        XCTAssertEqual(e.payLoanInstalmentNow(loanID: loanID), .alreadySettled)
        XCTAssertTrue(e.loanRecords().first { $0.id == loanID }?.thisMonthSettled ?? false)
        let upcoming = e.financeOverview().upcoming.filter { $0.id == "loan\(loanID)" }
        XCTAssertTrue(upcoming.allSatisfy { $0.daysAway > 25 }, "the next month's is shown, not this month's")
        for _ in 0..<75 { _ = e.nextDay(); _ = control.nextDay() }
        let early = installments(e, id), ctl = installments(control, id)
        XCTAssertEqual(early.count, ctl.count, "same number of instalments over the period: the early one replaced one")
        let b1 = e.state.loans.first { $0.id == loanID }?.balance ?? 0
        let b2 = control.state.loans.first { $0.id == loanID }?.balance ?? 0
        XCTAssertEqual(b1, b2, accuracy: 2, "principal is the same: nothing was paid twice")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testPayoffChargesInterestAccruedToTheDay() throws {
        var (e, id, loanID) = try world()
        while true {
            let l = try XCTUnwrap(e.state.loans.first { $0.id == loanID })
            let d = GameCalendar.date(week: e.state.week, dayOffset: e.state.day)
            if Banking.paidThroughMonth(l) != nil, d.day >= 12, !Banking.instalmentSettled(l, state: e.state) { break }
            _ = e.nextDay()
            if e.state.week > 40 { break }
        }
        let q = try XCTUnwrap(e.loanPayoffQuote(loanID: loanID))
        XCTAssertGreaterThan(q.accruedInterest, 0, "part-month interest is owed at payoff")
        let cash0 = try e.state.cash
        XCTAssertTrue(e.payOffLoan(loanID: loanID))
        XCTAssertNil(e.state.loans.first { $0.id == loanID })
        XCTAssertEqual(cash0 - (e.state.cash ?? 0), q.total, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testDisplayedInstalmentAfterPartRepaymentIsTheOneCollected() throws {
        var (e, id, loanID) = try world(loanAmount: 200_000)
        XCTAssertTrue(e.repayLoan(id: loanID, amount: 80_000))
        let shown = try XCTUnwrap(e.loanRecords().first { $0.id == loanID }).instalment
        let listed = try XCTUnwrap(e.financeOverview().upcoming.first { $0.id == "loan\(loanID)" }).amount
        XCTAssertEqual(listed, shown, accuracy: 1)
        let before = installments(e, id).count
        for _ in 0..<45 { _ = e.nextDay() }
        let collected = installments(e, id)
        XCTAssertGreaterThan(collected.count, before)
        XCTAssertEqual(collected.first ?? 0, shown, accuracy: max(5, shown * 0.01), "the instalment shown before month end is the one collected")
    }

    func testScheduleFromTheLiveLoan() throws {
        var (e, id, loanID) = try world()
        XCTAssertTrue(e.repayLoan(id: loanID, amount: 50_000))
        let rows = e.loanSchedule(loanID: loanID)
        let l = try XCTUnwrap(e.state.loans.first { $0.id == loanID })
        XCTAssertFalse(rows.isEmpty)
        XCTAssertEqual(rows.reduce(0) { $0 + $1.principal }, l.balance, accuracy: 2)
        XCTAssertEqual(rows.last?.balance ?? -1, 0, accuracy: 1)
        XCTAssertEqual(rows.first?.number, 1)
        _ = id
        _ = e.payLoanInstalmentNow(loanID: loanID)
        let after = e.loanSchedule(loanID: loanID)
        XCTAssertNotEqual(after.first?.dateText, rows.first?.dateText, "paid this month: the schedule starts next month")
    }

    func testTwoStageFlowAssessmentThenAgreement() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 5)
        e.update { s, _, _ in s.credit = 90; s.loans.removeAll(); Ledger.move(&s, 50_000_000, why: "Test funds") }
        let a = e.loanAssessment(kind: "cons")
        XCTAssertTrue(a.approved)
        XCTAssertGreaterThan(a.maximum, a.minimum)
        XCTAssertEqual(a.payoutAccounts.map(\.id), [.current])
        XCTAssertFalse(a.examplesAtMaximum.isEmpty)
        XCTAssertTrue(a.conditions.count >= 3)
        let docs = LoanDocuments(fullName: e.state.player.name, incomeProof: .payslips)
        let cash0 = e.state.cash
        if case .approved = e.applyForLoan(kind: "cons", amount: a.maximum + 100_000, termMonths: 36, documents: docs, agreed: true) { XCTFail("above the maximum") }
        XCTAssertEqual(e.state.cash, cash0)
        let amount = (a.maximum / 2 / 1000).rounded() * 1000
        guard case .approved(let loanID, let fee, let net) = e.applyForLoan(kind: "cons", amount: amount, termMonths: 36, documents: docs, agreed: true) else { return XCTFail("approved") }
        XCTAssertEqual(net, amount - fee, accuracy: 1)
        XCTAssertEqual(e.state.cash - cash0, net, accuracy: 2, "the money went into the account")
        let rec = try XCTUnwrap(e.loanRecords().first { $0.id == loanID })
        XCTAssertEqual(rec.payoutAccount, "current")
        XCTAssertEqual(rec.arrangementFee, fee, accuracy: 0.5)
        XCTAssertTrue(rec.number.hasPrefix("LN-"))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testSaveLoadKeepsLoanMonthMarker() throws {
        var (e, _, loanID) = try world()
        _ = e.payLoanInstalmentNow(loanID: loanID)
        let back = try JSONDecoder().decode(GameState.self, from: try JSONEncoder().encode(e.state))
        XCTAssertEqual(back, e.state)
        XCTAssertNotNil(Banking.paidThroughMonth(try XCTUnwrap(back.loans.first { $0.id == loanID })))
    }

    func testTheAgreementSpeaksOfYourCreditAndMonthlyPayments() throws {
        let e = try ScenarioTests.engine()
        let text = e.loanAgreement(kind: "cons", amount: 100_000, termMonths: 36).map(\.body).joined(separator: " ")
        XCTAssertTrue(text.contains("your credit, which is \(Banking.creditWord(e.state.credit).lowercased())"), text)
        XCTAssertFalse(text.contains("credit band"), text)
        XCTAssertFalse(text.lowercased().contains("instalment"), text)
    }
}
