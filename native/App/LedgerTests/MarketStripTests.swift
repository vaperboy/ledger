import XCTest
@testable import Ledger

final class MarketStripTests: XCTestCase {
    private func stats(_ json: String) throws -> MarketStats { try JSONDecoder().decode(MarketStats.self, from: Data(json.utf8)) }

    func testPlaceStripScalesTheServerFigureToThisPlaceAndSaysWhenItWidened() throws {
        let s = try stats(#"{"deals":4,"days":60,"price":1100,"low":900,"high":1500,"bandLow":1000,"bandHigh":1200,"scope":"country","base":2000000,"mille":1000,"kind":"emptyPlot","sizeFrom":200}"#)
        let read = MarketStripWords.place(s, rent: false, land: true, countryName: "Norway", yours: 2_420_000, yoursWhat: "This plot")
        XCTAssertEqual(read.price, 2_200_000)
        XCTAssertEqual(read.low, 1_800_000)
        XCTAssertEqual(read.yoursLabel, "This plot: +10%")
        XCTAssertEqual(read.source, "Too few sales here. Average of 4 sales of 200 to 300 m\u{00B2} plots in all of Norway, last 60 days.")
    }

    func testNoAverageIsShownAsTheGamesOwnPrice() throws {
        let s = try stats(#"{"deals":1,"days":90,"scope":"none","mille":1040}"#)
        let read = MarketStripWords.company(s, value: 1000, trade: "Cafe", countryName: "Norway", yours: nil, yoursWhat: "Your price")
        XCTAssertEqual(read.price, 1040)
        XCTAssertNil(read.low)
        XCTAssertEqual(read.source, "Too few recent sales for an average. This is what the company earns and owns.")
    }
}
