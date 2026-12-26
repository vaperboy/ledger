import XCTest
import GameCore
import Finance
import Businesses
import Events
import Simulation

final class CompanyEndTests: XCTestCase {
    private func game() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 300_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
        }
        return (e, id)
    }

    func testAnAuditSuspensionCannotBeEndedByTheOwner() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .closed
            s.companies[i].noteClosedByAuthorities()
            s.companies[i].set(CompanyKey.closedWeeksLeft, 6)
        }
        XCTAssertNotEqual(e.reopenCompany(companyID: id), .ok)
        XCTAssertEqual(e.state.company(id)?.status, .closed)
    }

    func testAClosureTheOwnerChoseCanBeEndedAndOldSavesReadAsTheOwners() throws {
        var (e, id) = try game()
        XCTAssertEqual(e.closeCompany(companyID: id, weeks: 4), .ok)
        XCTAssertEqual(e.state.company(id)?.closedReason, .owner)
        XCTAssertEqual(e.reopenCompany(companyID: id), .ok)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .closed
            s.companies[i].raw["closeWhy"] = nil
        }
        XCTAssertEqual(e.state.company(id)?.closedReason, .owner)
        XCTAssertNil(e.state.company(id)?.end)
    }

    func testClosingForGoodKeepsTheLastBill() throws {
        var (e, id) = try game()
        let terms = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertTrue(e.windUpCompany(companyID: id, now: 0))
        XCTAssertEqual(e.state.company(id)?.end?.bill?.paid, 0)
        e.settleClosingAuctions(now: 3 * 86_400)
        let end = try XCTUnwrap(e.state.company(id)?.end)
        XCTAssertEqual(end.kind, .closed)
        XCTAssertEqual(end.week, e.state.week)
        XCTAssertEqual(end.bill?.things, terms.saleValue)
        XCTAssertEqual(end.bill?.paid, terms.toOwner)
        let back = try JSONDecoder().decode(GameState.self, from: try JSONEncoder().encode(e.state))
        XCTAssertEqual(back.company(id)?.end, end)
    }

    func testASaleKeepsThePriceAndTheBuyer() throws {
        var (e, id) = try game()
        var done = false
        e.update { s, data, ctx in done = CompanySale.completeServerSale(&s, companyID: id, price: 120_000, buyer: "Jun Park", data: data, context: ctx) }
        XCTAssertTrue(done)
        let end = try XCTUnwrap(e.state.company(id)?.end)
        XCTAssertEqual(end.kind, .sold)
        XCTAssertEqual(end.price, 120_000)
        XCTAssertEqual(end.buyer, "Jun Park")
    }

    func testTheRenameCheckChangesNothing() throws {
        var (e, id) = try game()
        let name = try XCTUnwrap(e.state.company(id)?.name)
        let cash = e.state.cash
        XCTAssertEqual(e.renameCheck(companyID: id, to: "Blue Door Cafe"), .ok)
        XCTAssertEqual(e.renameCheck(companyID: id, to: "x"), .tooShort)
        XCTAssertEqual(e.state.company(id)?.name, name)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.renameCompany(companyID: id, to: "Blue Door Cafe"), .ok)
    }

    func testAResearchReportCarriesItsFigures() throws {
        var (e, id) = try game()
        e.update { s, d, _ in
            MarketResearch.buy(&s, companyID: id, optionID: "forecast", data: d)
            s.week += 5
            MarketResearch.weekly(&s, data: d)
        }
        let report = try XCTUnwrap(e.research(companyID: id).last)
        let facts = try XCTUnwrap(report.facts)
        XCTAssertGreaterThan(facts.total, -1)
        XCTAssertGreaterThanOrEqual(facts.takenNow, 0)
    }
}
