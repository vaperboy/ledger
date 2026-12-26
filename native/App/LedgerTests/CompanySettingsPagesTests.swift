import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class CompanySettingsPagesTests: XCTestCase {
    private func terms(sale: Double, loans: Double, bills: Double, from: Double, owner: Double) -> GameEngine.WindUpTerms? {
        guard var e = try? GameEngine.showcase(wealthy: false), let id = e.state.liveCompanies.first?.id, var t = e.windUpTerms(companyID: id) else { return nil }
        t.saleValue = sale
        t.loans = loans
        t.bills = bills
        t.debts = loans + bills
        t.fromAccount = from
        t.toOwner = owner
        return t
    }

    func testReceiptLinesAddUpToWhatYouGet() throws {
        let t = try XCTUnwrap(terms(sale: 10_000, loans: 2_000, bills: 1_000, from: 0, owner: 4_200))
        let r = CloseReceipt.make(t)
        XCTAssertFalse(r.isPaying)
        XCTAssertEqual(r.lines.reduce(0) { $0 + $1.amount }, r.total, accuracy: 0.5)
        XCTAssertEqual(r.lines.count, 4)
    }

    func testReceiptSaysWhatYouPayWhenDebtsAreLarger() throws {
        let t = try XCTUnwrap(terms(sale: 1_000, loans: 3_000, bills: 0, from: 2_000, owner: 0))
        let r = CloseReceipt.make(t)
        XCTAssertTrue(r.isPaying)
        XCTAssertEqual(r.total, 2_000)
    }

    func testSettingsSummaryFollowsTheCompany() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.liveCompanies.first { $0.status == .open })
        let s = try XCTUnwrap(CompanySettingsSummary.make(e, companyID: co.id))
        XCTAssertEqual(s.name, co.name)
        XCTAssertTrue(s.isOpen)
        XCTAssertFalse(s.isClosed)
        XCTAssertLessThanOrEqual(s.papersHeld, s.papersTotal)
    }

    func testSetupSummaryCountsWhatIsStillNeeded() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .loan)
        _ = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID, quickSetup: false)
        let co = try XCTUnwrap(e.state.companies.first { $0.status == .setup })
        let s = SetupChecklistSummary.make(e, companyID: co.id)
        XCTAssertEqual(s.stillNeeded, max(0, s.toSpend - e.state.cash), accuracy: 0.5)
        XCTAssertEqual(s.openingDays, e.daysToOpeningCheck(companyID: co.id))
        XCTAssertEqual(s.done, s.items.filter { $0.isDone }.count)
    }
}
