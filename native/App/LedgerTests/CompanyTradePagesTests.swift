import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class CompanyTradePagesTests: XCTestCase {
    private func founded(_ tradeID: String) throws -> (GameEngine, Company) {
        var e = try GameEngine.showcase(wealthy: true)
        guard case .success(let id) = e.startCompany(tradeID: tradeID, cityID: e.state.player.cityID) else { throw CocoaError(.featureUnsupported) }
        return (e, try XCTUnwrap(e.state.company(id)))
    }

    func testEveryCarBodyHasItsOwnPicture() {
        XCTAssertEqual(VehiclePhotos.style(family: "coupe"), .sports)
        XCTAssertEqual(VehiclePhotos.style(family: "hatch"), .hatchback)
        XCTAssertEqual(VehiclePhotos.style(family: "sedan"), .saloon)
        XCTAssertEqual(VehiclePhotos.style(family: "suv"), .suv)
        XCTAssertEqual(VehiclePhotos.style(family: "truck"), .pickup)
        XCTAssertEqual(VehiclePhotos.style(family: "car_ev"), .electric)
        XCTAssertEqual(VehiclePhotos.style(family: "van_l"), .van)
    }

    func testPropertyAmountsAndWaits() {
        XCTAssertEqual(PropertyFloor.amount(1, "flats"), "1 flat")
        XCTAssertEqual(PropertyFloor.amount(3, "spaces"), "3 spaces")
        XCTAssertEqual(PropertyFloor.amount(40, "m2"), "40 m\u{00B2}")
        XCTAssertEqual(UsedCarYardSummary.waitText(0.4), "1 week")
        XCTAssertEqual(UsedCarYardSummary.waitText(80), "Over a year")
        XCTAssertEqual(CarDealerSummary.lookingText(0), "Nobody looking")
        XCTAssertEqual(CarDealerSummary.lookingText(0.2), "Few looking")
        XCTAssertEqual(CarDealerSummary.lookingText(2.6), "3 looking")
        XCTAssertEqual(CarDealerSummary.soldWhen(weeksAgo: 1), "Sold this week")
        XCTAssertEqual(CarDealerSummary.soldWhen(weeksAgo: 3), "Sold 3 weeks ago")
    }

    func testShowroomHeadlineCountsThePlaces() throws {
        let (e, co) = try founded("cardealer")
        let s = CarDealerSummary.make(e, co)
        XCTAssertEqual(s.headline, "\(s.used) of \(s.total) places full")
        XCTAssertEqual(s.facts.map(\.label), ["sold this month", "people looking", "profit"])
        XCTAssertTrue(s.sold.isEmpty)
    }

    func testSaleExtrasNeedApprovalBeforeTheyAreOn() throws {
        let (e, co) = try founded("cardealer")
        let s = DealerAddonsSummary.make(e, co)
        XCTAssertTrue(s.rowSubtitle(.loan, nil).hasPrefix("Needs approval, "))
        XCTAssertEqual(s.facts(priceStep: 1).count, 3)
    }
}
