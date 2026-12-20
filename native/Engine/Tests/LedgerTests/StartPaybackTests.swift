import XCTest
import GameCore
import Countries
@testable import Businesses
import Simulation

final class StartPaybackTests: XCTestCase {
    private func firstRunGame(_ country: String) throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: country, playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
    }

    func testEveryChoosableTradeCanBeGivenAPaybackFigure() throws {
        for country in ["UK", "NO", "US"] {
            let e = try firstRunGame(country)
            let choosable = e.tradePickerRows().filter { $0.blocked == nil && $0.isFunded && $0.startUpCost != nil }
            XCTAssertFalse(choosable.isEmpty, country)
            for row in choosable {
                XCTAssertNotNil(e.startFacts(tradeID: row.tradeID), "\(country) \(row.tradeID) would read Working out payback for ever")
            }
        }
    }

    func testEveryTradeTheCardsOfferHasAnEstimateRunning() throws {
        let e = try firstRunGame("UK")
        let offered = Set(e.tradePickerRows().filter { $0.blocked == nil && $0.isFunded && $0.startUpCost != nil }.map { $0.tradeID })
        let estimated = Set(e.startableRows().filter { $0.isFunded }.map { $0.tradeID })
        XCTAssertEqual(offered.subtracting(estimated), [], "choosable trades the estimate never covers")
    }
}
