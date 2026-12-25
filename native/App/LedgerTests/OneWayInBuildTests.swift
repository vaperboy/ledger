import XCTest
@testable import Ledger

@MainActor
final class OneWayInBuildTests: XCTestCase {
    func testPlotRowsSitOnTheFirstPage() {
        XCTAssertEqual(PlotScreen.offers(building: false, paying: false, letting: false), [.rent, .sell, .dress])
        XCTAssertEqual(PlotScreen.offers(building: false, paying: true, letting: false), [.rent, .sell, .dress])
        XCTAssertEqual(PlotScreen.offers(building: false, paying: true, letting: true), [.seeLetting, .sell, .dress])
        XCTAssertEqual(PlotScreen.offers(building: true, paying: false, letting: false), [.dress])
        XCTAssertEqual(PlotScreen.offers(building: true, paying: false, letting: true), [.seeLetting, .dress])
    }

    func testBuildingsAndPlotsForSaleAreUnderHomes() {
        XCTAssertFalse(MarketCategory.allCases.map(\.rawValue).contains("Places"))
    }

    func testHomesFollowTheSortAndTheSearch() {
        let cards: [HomeCard] = [
            HomeCard(id: "a", title: "Flat", line: "Centre", price: "", countryCode: "gb", tier: 1, luxuryItemID: "", amount: 300),
            HomeCard(id: "b", title: "House", line: "Outskirts", price: "", countryCode: "gb", tier: 1, luxuryItemID: "", amount: 100),
        ]
        XCTAssertEqual(HomeCard.ordered(cards, by: .low).map(\.id), ["b", "a"])
        XCTAssertEqual(HomeCard.ordered(cards, by: .high).map(\.id), ["a", "b"])
        XCTAssertEqual(HomeCard.found(cards, query: "outskirts").map(\.id), ["b"])
    }
}
