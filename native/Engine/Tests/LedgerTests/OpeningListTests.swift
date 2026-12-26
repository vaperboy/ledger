import XCTest
@testable import Simulation
@testable import Businesses
import GameCore

final class OpeningListTests: XCTestCase {
    func testTheListAndPricesOfOpeningDayAreStillThereAWeekLater() throws {
        for trade in ["cleaning", "hair", "conv", "cafe", "bakery", "plumber"] {
            var e = try GameEngine.newTestGame(countryCode: "FR", playerName: "Tester", seed: 11)
            guard e.data.catalog[trade] != nil else { continue }
            e.update { s, _, _ in s.cash = 5_000_000 }
            guard case .success(let id) = e.startCompany(tradeID: trade, cityID: "") else { XCTFail(trade); continue }
            for _ in 0..<60 where e.state.company(id)?.status != .open { e.nextDay() }
            let first = e.salesItems(companyID: id)
            XCTAssertFalse(first.isEmpty, trade)
            for _ in 0..<8 { e.nextDay() }
            let later = e.salesItems(companyID: id)
            XCTAssertEqual(first.map(\.name), later.map(\.name), trade)
            for (a, b) in zip(first, later) { XCTAssertEqual(a.price, b.price, accuracy: max(1, a.price * 0.05), "\(trade) \(a.name)") }
        }
    }

    func testTheTeamPromisedInTheContractIsTheTeamForThatSize() throws {
        let e = try GameEngine.newTestGame(countryCode: "FR", playerName: "Tester", seed: 11)
        for (trade, bd) in e.data.catalog.all.map({ ($0.id, $0) }) where bd.id == "cleaning" || bd.id == "cafe" {
            let small = try XCTUnwrap(CompanySetup.estimate(tradeID: trade, cityID: "", size: 0.25, state: e.state, data: e.data))
            let large = try XCTUnwrap(CompanySetup.estimate(tradeID: trade, cityID: "", size: 2, state: e.state, data: e.data))
            XCTAssertLessThan(small.heads, large.heads, trade)
            XCTAssertLessThanOrEqual(small.coreHeads, small.heads, trade)
        }
    }
}
