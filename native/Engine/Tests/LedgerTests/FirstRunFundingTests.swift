import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class FirstRunFundingTests: XCTestCase {
    private func figures(_ e: GameEngine) -> (cash: Double, loan: Double, grant: Double, status: CompanyStatus?, start: [String: Double]) {
        let start = e.state.rest["start"]
        let keys = ["cash", "own", "grant", "loan", "weeks"]
        return (e.state.cash, e.state.loans.filter { $0.name == OpeningLoan.label }.reduce(0) { $0 + $1.balance }, StartGrant.amount(e.state),
                e.state.companies.first?.status, Dictionary(uniqueKeysWithValues: keys.map { ($0, start?[$0].double ?? -1) }))
    }

    func testFoundingCafeThroughTheSharedFlowGivesTheOldFreshStartMoney() throws {
        for country in ["UK", "NO"] {
            let old = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: true)
            var new = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
            XCTAssertTrue(new.state.companies.isEmpty)
            let city = new.state.player.cityID
            guard case .success = new.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: new.affordableStartSize(tradeID: "cafe", cityID: city), name: "Test Cafe", pick: nil) else {
                return XCTFail("\(country): cafe was not founded")
            }
            let a = figures(old), b = figures(new)
            XCTAssertEqual(b.cash, a.cash, accuracy: 1, "\(country) cash")
            XCTAssertEqual(b.loan, a.loan, accuracy: 1, "\(country) loan")
            XCTAssertEqual(b.grant, a.grant, accuracy: 1, "\(country) grant")
            XCTAssertEqual(b.status, a.status, country)
            XCTAssertEqual(b.status, .open, country)
            XCTAssertEqual(b.start, a.start, country)
            XCTAssertGreaterThan(a.loan, 0, country)
            XCTAssertFalse(LifeStories.firstRunPending(new.state), "\(country) the pending mark ends with the founding")
        }
    }

    func testCafeIsAffordableInTheFirstRunPickerAndNoMoneyIsLentBeforeFounding() throws {
        for country in ["UK", "NO"] {
            let e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
            let row = try XCTUnwrap(e.tradePickerRows().first { $0.tradeID == "cafe" })
            XCTAssertNil(row.blocked, country)
            XCTAssertTrue(row.isFunded, country)
            XCTAssertTrue(e.state.loans.isEmpty, country)
            XCTAssertGreaterThan(e.state.cash, 0, country)
        }
    }
}
