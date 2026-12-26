import XCTest
import Countries
import Simulation
@testable import Ledger

final class AirStayWordsTests: XCTestCase {
    func testPlacesLineCountsRentedOwnedAndHome() {
        XCTAssertEqual(StayWords.places(rented: 2, owned: 1, home: 0), "2 places rented, 1 owned")
        XCTAssertEqual(StayWords.places(rented: 1, owned: 0, home: 3), "1 place rented, 3 working from home")
    }

    func testLeaseLinePutsNoticeThenMissedThenNextRent() {
        XCTAssertEqual(StayWords.lease(noticeGiven: true, endsInDays: 12, missed: 1, nextRentInDays: 3, months: 12), "Notice given, ends in 12 days.")
        XCTAssertEqual(StayWords.lease(noticeGiven: false, endsInDays: nil, missed: 1, nextRentInDays: 3, months: 12), "1 missed payment.")
        XCTAssertEqual(StayWords.lease(noticeGiven: false, endsInDays: nil, missed: 0, nextRentInDays: 3, months: 12), "Next rent in 3 days. Term 12 months.")
    }

    func testPriceUnit() {
        XCTAssertEqual(StayWords.priceUnit(sale: true), "to buy")
        XCTAssertEqual(StayWords.priceUnit(sale: false), "a month")
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheCardLineIsPlainWords() {
        XCTAssertEqual(StayWords.placeLine(kind: "shop", building: "Shop / retail unit", squareMetres: 48, desks: nil, street: .busy, city: nil), "Shop, 48 m\u{00B2}, busy street")
        XCTAssertEqual(StayWords.placeLine(kind: "shop", building: "Shop / retail unit", squareMetres: 48, desks: nil, street: .normal, city: "Oslo"), "Shop, 48 m\u{00B2}, some people walking by, Oslo")
        XCTAssertEqual(StayWords.placeLine(kind: "office", building: "Office", squareMetres: 30, desks: 1, street: .quiet, city: nil), "Office, 30 m\u{00B2}, 1 desk, quiet street")
    }

    @MainActor
    func testTheLowestRentIsWrittenInFull() throws {
        let cur = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe").homeCurrency
        XCTAssertEqual(StayWords.results(count: 82, cities: ["Bergen", "Oslo"], lowestRent: (4100, cur)),
                       "82 places \u{00B7} Bergen, Oslo \u{00B7} from " + cur.amount(4100) + " a month")
    }

    func testTheSectionBarHidesGoingDownAndComesBackGoingUp() {
        XCTAssertTrue(StayBar.hidden(false, from: 100, to: 140))
        XCTAssertFalse(StayBar.hidden(true, from: 140, to: 100))
        XCTAssertFalse(StayBar.hidden(true, from: 20, to: 0))
        XCTAssertTrue(StayBar.hidden(true, from: 100, to: 101))
    }

    func testAListingShowsThePremisesAndOnlyTheSearchPillStaysOnTop() throws {
        let app = try source("Features/AirStay/AirStayApp.swift")
        XCTAssertTrue(app.contains("AirStayPhoto(source: c.photo, badge: c.fits, place: .offer(c.id), tag: c.tag)"))
        XCTAssertTrue(app.contains("stay-show-on-map"))
        let page = try XCTUnwrap(app.range(of: "private func explorePage"))
        let end = try XCTUnwrap(app.range(of: "private var categoryTabs"))
        XCTAssertFalse(app[page.lowerBound..<end.lowerBound].contains("AirStayCategoryTabs"))
        let chrome = try source("Features/AirStay/AirStayChrome.swift")
        XCTAssertFalse(chrome.contains("MBAppTools(place: \"AirStay\")"))
    }
}
