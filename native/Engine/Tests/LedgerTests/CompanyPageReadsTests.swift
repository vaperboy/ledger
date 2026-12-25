import XCTest
import GameCore
import Finance
import Businesses
import Countries
@testable import Simulation

final class CompanyPageReadsTests: XCTestCase {
    private func start() throws -> (GameEngine, Int) {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.companies.first { $0.status == .open && e.state.premises(ofBusiness: $0.id).isRented })
        return (e, co.id)
    }

    func testClosureQuoteIsReadOnlyAndUsesTheRealCosts() throws {
        let (e, id) = try start()
        let before = e.state
        let two = try XCTUnwrap(e.closureQuote(companyID: id, weeks: 2, giveUpRent: false))
        let four = try XCTUnwrap(e.closureQuote(companyID: id, weeks: 4, giveUpRent: false))
        XCTAssertEqual(e.state.cash, before.cash)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertGreaterThan(two.rent, 0)
        XCTAssertEqual(four.rent, two.rent * 2, accuracy: 2)
        if two.wages > 0 { XCTAssertEqual(four.wages, two.wages * 1.4, accuracy: two.wages * 0.05) }
        XCTAssertEqual(try XCTUnwrap(e.closureQuote(companyID: id, weeks: 4, giveUpRent: true)).rent, 0)
    }

    func testWindUpTermsSplitDebtsIntoLoansAndBills() throws {
        let (e, id) = try start()
        let t = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertEqual(t.loans + t.bills, t.debts, accuracy: 0.001)
    }

    func testNoOpeningCountdownForAnOpenCompany() throws {
        let (e, id) = try start()
        XCTAssertNil(e.daysToOpeningCheck(companyID: id))
    }

    func testACompanyOpensOnTheDayTheCountdownNames() throws {
        var (e, id) = try CompanyPageReadsTests.founded()
        _ = e.quickSetup(companyID: id)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var docs = s.companies[i].value(CompanyKey.documents)
            for key in docs.object.keys { docs[key]["st"] = "ok" }
            s.companies[i].set(CompanyKey.documents, docs)
        }
        XCTAssertEqual(e.state.company(id)?.status, .setup)
        XCTAssertEqual(e.openingChecklist(companyID: id).filter { !$0.isDone }.map { $0.id }, [])
        let days = try XCTUnwrap(e.daysToOpeningCheck(companyID: id))
        XCTAssertTrue((1...7).contains(days))
        for day in 1...days {
            _ = e.nextDay()
            if day < days { XCTAssertEqual(e.state.company(id)?.status, .setup) }
        }
        XCTAssertEqual(e.state.company(id)?.status, .open)
    }

    static func founded(size: Double? = nil) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .loan, tutorial: false)
        e.update { s, _, _ in Ledger.move(&s, 5_000_000, why: "Test") }
        let city = e.state.player.cityID
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: city, size: size, quickSetup: false) else { throw CocoaError(.fileReadUnknown) }
        return (e, id)
    }
}
