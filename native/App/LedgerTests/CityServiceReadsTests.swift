import XCTest
import Simulation
@testable import Ledger

final class CityServiceReadsTests: XCTestCase {
    private func job(_ id: String, stage: String, government: Bool = false, trades: [String] = ["cleaning"]) throws -> CityServiceJob {
        let fields: [String: Any] = ["id": id, "placeID": "p" + id, "address": "1 Havn Gate", "area": 0, "x": 0, "y": 0, "kind": "dirtyOffice",
                                     "stage": stage, "government": government, "market": 1800, "trades": trades, "openedAt": 0, "expiresAt": 259_200]
        return try JSONDecoder().decode(CityServiceJob.self, from: JSONSerialization.data(withJSONObject: fields))
    }

    private func row(_ owner: String, _ place: String, mine: Bool) -> CityServiceCustomerRow {
        CityServiceCustomerRow(ownerID: owner, company: "own.1", name: owner + " AS", mine: mine, placeID: place, address: "\(place) Havn Gate", area: 0)
    }

    func testNearbyShowsOnlyOpenWorkForMyTrade() throws {
        let jobs = try [job("1", stage: "advertised"), job("2", stage: "waiting"), job("3", stage: "waiting", government: true),
                        job("4", stage: "advertised", trades: ["plumber"])]
        XCTAssertEqual(CityServiceReads.nearby(jobs, trade: "cleaning", inbox: nil).map(\.id), ["1", "3"])
    }

    func testStreetNeedsTheLargestShareOfCustomers() {
        let rows = [row("me", "1", mine: true), row("me", "2", mine: true), row("me", "3", mine: true), row("other", "4", mine: false)]
        let streets = CityServiceReads.streets(companyID: 7, trade: "cleaning", rows: rows)
        XCTAssertEqual(streets.map(\.mine), [true])
        XCTAssertEqual(streets.first?.share, 75)
        XCTAssertLessThan(CityServiceReads.travelPercent(companyID: 7, trade: "cleaning", rows: rows), 100)
    }

    func testARefusedOfferGetsShortWords() {
        XCTAssertEqual(CityServiceAction.words(OnlineError.rejected("offer_limit")), "This company has sent all its offers for today.")
    }
}
