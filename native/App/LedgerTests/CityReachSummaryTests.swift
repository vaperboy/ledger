import XCTest
import Property
import Simulation
@testable import Ledger

final class CityReachSummaryTests: XCTestCase {
    private func haul(range: CityHaulRange, metres: Int?, port: CityPortKind? = nil) -> SupplierHaul {
        let site = CitySite(countryCode: "NO", cityID: "oslo", cityName: "Oslo", placeID: nil, address: nil, area: nil)
        return SupplierHaul(sellerID: "s", from: site, to: site, port: port, range: range, metres: metres, mode: .road, days: 1, shippingPerUnit: 0)
    }

    func testDistanceWords() {
        XCTAssertEqual(SupplierPlacesSummary.distance(402), "400 m")
        XCTAssertEqual(SupplierPlacesSummary.distance(2100), "2.1 km")
        XCTAssertEqual(SupplierPlacesSummary.distance(305_400), "305 km")
        XCTAssertEqual(SupplierPlacesSummary.line(haul(range: .sameCity, metres: 2100, port: .harbour)), "Oslo harbour, 2.1 km")
        XCTAssertEqual(SupplierPlacesSummary.line(haul(range: .sameCountry, metres: nil)), "Oslo")
    }
}
