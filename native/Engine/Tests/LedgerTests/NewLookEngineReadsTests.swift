import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class NewLookEngineReadsTests: XCTestCase {
    private func game(seed: Int = 7) throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, .me, 500_000_000, why: "Test funds") }
        return e
    }

    private func cafe(_ e: inout GameEngine) throws -> Int {
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        return id
    }

    func testRoutinePayrollTheCompanyCanPayIsNotAnAlert() throws {
        var e = try game()
        let id = try cafe(&e)
        for _ in 0..<(60 * 7) { e.nextDay() }
        XCTAssertNil(e.payrollAlerts().first { $0.companyID == id && !$0.isLate }, "the 'Approve routine payroll' rule covers it")
    }

    func testLoansAndStatementsAreListedOnTheOneAccount() throws {
        var e = try game()
        let id = try cafe(&e)
        let biz = e.loanOffer(kind: "biz", amount: 1, companyID: id).maximum / 2, cons = e.loanOffer(kind: "cons", amount: 1, companyID: nil).maximum / 2
        XCTAssertGreaterThan(biz, 0); XCTAssertGreaterThan(cons, 0)
        XCTAssertEqual(e.takeLoan(kind: "biz", amount: biz, termMonths: 36, companyID: id), .ok)
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: cons, termMonths: 24, companyID: nil), .ok)
        let bank = e.bankAccounts()
        XCTAssertEqual(bank.rows.first { $0.id == .personal }?.loanCount, e.state.loans.filter { $0.balance > 0 }.count)
        XCTAssertEqual(bank.rows.first { $0.id == .investments }?.loanCount, 0)
        XCTAssertEqual(bank.rows.map(\.id), [.personal, .investments])
        let me = try XCTUnwrap(e.bankAccount(.personal))
        XCTAssertTrue(me.loans.map(\.kind).contains("cons"))
        XCTAssertTrue(me.loans.map(\.kind).contains("biz"))
        XCTAssertGreaterThan(me.loans.first { $0.kind == "biz" }?.yearlyRate ?? 0, 0)
        XCTAssertTrue(me.upcoming.contains { $0.kind == .loan })
        XCTAssertFalse(me.recent.isEmpty)
        XCTAssertEqual(me.statements.map(\.kind), ReportKind.allCases)
        XCTAssertEqual(e.bankAccount(.investments)?.loans.count, 0)
        XCTAssertEqual(bank.total, bank.rows.reduce(0) { $0 + $1.balance }, accuracy: 0.01)
    }

    func testEachCompanyHasItsOwnBankView() throws {
        var e = try game()
        let id = try cafe(&e)
        let biz = e.loanOffer(kind: "biz", amount: 1, companyID: id).maximum / 2
        XCTAssertEqual(e.takeLoan(kind: "biz", amount: biz, termMonths: 36, companyID: id), .ok)
        for _ in 0..<15 { e.nextDay() }
        let row = try XCTUnwrap(e.bankCompanyAccounts().first { $0.id == .company(id) })
        XCTAssertEqual(row.kind, .company)
        XCTAssertEqual(row.loanCount, 1)
        let detail = try XCTUnwrap(e.bankAccount(.company(id)))
        XCTAssertEqual(detail.loans.map(\.kind), ["biz"])
        XCTAssertEqual(detail.balance, e.state.company(id)?.cash)
        XCTAssertEqual(e.bankTransactions(.company(id)).count, e.companyMovements(companyID: id).count)
        XCTAssertNil(e.bankAccount(.company(id + 999)))
        XCTAssertEqual(e.bankTransactions(.personal, limit: 4000).count, e.state.statement.count, "the personal account lists only its own lines")
        let statement = try XCTUnwrap(e.bankStatement(.company(id), kind: .week))
        XCTAssertEqual(statement.opening + statement.moneyIn - statement.moneyOut, statement.closing, accuracy: 0.01)
    }

    func testTradePickerPricesTheHomeCityAndSplitsTheCost() throws {
        let e = try game()
        let city = e.state.player.cityID
        let rows = e.tradePickerRows()
        XCTAssertEqual(rows.count, e.data.catalog.all.filter { !SpecialFamilies.isRetired($0) }.count, "retired trades are not offered")
        let row = try XCTUnwrap(rows.first { $0.tradeID == "cafe" })
        XCTAssertEqual(row.startUpCost, e.tradeAffordability().first { $0.tradeID == "cafe" }?.cost)
        XCTAssertEqual(row.sector, e.data.catalog["cafe"]?.category)
        XCTAssertLessThanOrEqual(row.staffMin, row.staffMax)
        let uk = e.data.countries["UK"]!
        let small = try XCTUnwrap(uk.cities.first { $0.name == "Small town" })
        let big = try XCTUnwrap(uk.cities.first { $0.name == "London" })
        XCTAssertEqual(e.tradePickerRows(cityID: big.id).first { $0.tradeID == "cafe" }?.demand, .high)
        XCTAssertEqual(e.tradePickerRows(cityID: small.id).first { $0.tradeID == "cafe" }?.demand, .low)
        let b = try XCTUnwrap(e.startUpCostBreakdown(tradeID: "cafe", cityID: city))
        XCTAssertEqual(b.lines.prefix(3).map(\.label), ["Registration and licences", "Fit-out and equipment", "Deposit and first month"])
        XCTAssertEqual(b.total, row.startUpCost!, accuracy: 0.5)
        XCTAssertEqual(b.lines.reduce(0) { $0 + $1.amount }, b.total, accuracy: 0.01)
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city, size: 1))
        let pick = NewCompanyPlan.Pick(listingIndex: plan.options[0].index, buy: true)
        let size = CompanySetup.recommendedSize(e.data.catalog["cafe"]!, city: uk.city(city)!)
        let bought = try XCTUnwrap(e.startUpCostBreakdown(tradeID: "cafe", cityID: city, premises: pick))
        XCTAssertEqual(bought.total, e.newCompanyPlan(tradeID: "cafe", cityID: city, size: size, pick: pick)!.total, accuracy: 0.5)
        XCTAssertTrue(bought.buying)
        let m = try XCTUnwrap(e.monthlyFixedCostEstimate(tradeID: "cafe", cityID: city))
        XCTAssertEqual(m.lines.first?.label, "Rent")
        XCTAssertEqual(m.lines.first { $0.id == "wages" }?.amount, e.newCompanyPlan(tradeID: "cafe", cityID: city, size: size)!.estimate.firstPayroll)
        XCTAssertEqual(m.total, m.lines.reduce(0) { $0 + $1.amount }, accuracy: 0.01)
        XCTAssertEqual(e.monthlyFixedCostEstimate(tradeID: "cafe", cityID: city, premises: pick)?.lines.first?.label, "Mortgage payment")
    }

    func testApplicantsShowOnlyWhatIsVisibleAndSearchesAreFree() throws {
        var e = try game()
        let id = try cafe(&e)
        let options = e.hiringSearchOptions()
        XCTAssertEqual(options.map(\.mode), [.ads, .agency])
        XCTAssertTrue(options.allSatisfy { $0.fee == 0 }, "searching costs nothing in the game today")
        let cashBefore = e.state.company(id)!.cash
        let found = e.searchWorkers(companyID: id, role: "barista", mode: .ads)
        XCTAssertEqual(e.state.company(id)!.cash, cashBefore)
        XCTAssertTrue(Hiring.applicantsFound(.ads).contains(found.count))
        let board = e.hiringBoard(companyID: id, role: "barista", personIDs: found.map(\.id))
        XCTAssertEqual(board.applicants.count, found.count)
        XCTAssertEqual(board.marketMonthly, e.marketWage(role: "barista", companyID: id))
        for (a, p) in zip(board.applicants, found) {
            XCTAssertFalse(a.cvImpression.isEmpty, "the CV in words, never a number")
            XCTAssertEqual(a.claimedExperienceYears, e.claimedExperienceYears(personID: p.id))
            XCTAssertTrue(a.trialObservations.isEmpty)
            XCTAssertTrue(["Seasoned", "Eager", "Steady"].contains(a.seems))
        }
        XCTAssertNil(e.applicant(personID: -1, companyID: id))
    }

    func testPersonalAccountHoldsNoCompanyMovements() throws {
        var e = try game()
        let id = try cafe(&e)
        for _ in 0..<30 { e.nextDay() }
        XCTAssertFalse(e.companyMovements(companyID: id).isEmpty)
        let name = try XCTUnwrap(e.state.company(id)?.name)
        XCTAssertFalse(e.bankTransactions(.personal, limit: 4000).contains { $0.label.hasPrefix(name + ":") })
        XCTAssertEqual(e.bankTransactions(.personal, limit: 4000).count, e.state.statement.count)
    }

    func testRunwayIsCappedAndReadsPlainly() {
        XCTAssertEqual(CompanyFigures.runwayWeeks(cash: 9_000_000_000, weeklyLoss: 1), CompanyFigures.runwayCapWeeks)
        XCTAssertEqual(CompanyFigures.weeksOfCash(cash: 9_000_000_000, weeklyCost: 1), CompanyFigures.runwayCapWeeks)
        XCTAssertEqual(CompanyFigures.runwayText(weeks: CompanyFigures.runwayCapWeeks), "5+ years")
        XCTAssertEqual(CompanyFigures.runwayText(weeks: 1.4), "1 week")
        XCTAssertEqual(CompanyFigures.runwayText(weeks: 9.9), "9 weeks")
        XCTAssertEqual(CompanyFigures.runwayText(weeks: 130), "2 years")
    }
}
