import XCTest
import GameCore
import Property
@testable import Simulation

final class CitySeekerReadsTests: XCTestCase {
    func testAHomeSaysWhoWantsToLiveThereAndTheSharesAddUp() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: id))
        let place = try XCTUnwrap(e.state.cityPlaceID(of: record.ref))
        let seekers = e.cityWantsHome(placeID: place)
        XCTAssertEqual(seekers.count, 4)
        XCTAssertEqual(seekers.map(\.share).reduce(0, +), 1, accuracy: 0.000001)
        XCTAssertFalse(seekers.contains { $0.note.isEmpty })
        XCTAssertTrue(e.cityWantsHome(placeID: "nowhere").isEmpty)
    }

    func testNoticeShortensTheStayAndARepairCostsMoneyAndRestoresTheHome() throws {
        var e = try BuildTestSupport.engine()
        let flats = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 2, condition: 60)
        try e.setTownRent(building: flats).get()
        let offer = try XCTUnwrap(e.cityTenantOffers(building: flats).max { $0.stayMonths < $1.stayMonths })
        XCTAssertTrue(e.chooseCityTenant(building: flats, offerID: offer.id))
        let status = try XCTUnwrap(e.cityTenantStatus(building: flats))
        XCTAssertEqual(status.complaints, 0)
        XCTAssertGreaterThan(status.repairPrice, 0)
        let cash = e.state.cash
        XCTAssertTrue(e.repairCityTenantHome(building: flats))
        XCTAssertEqual(cash - e.state.cash, status.repairPrice, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(e.cityTenantStatus(building: flats)).condition, 100)
        XCTAssertFalse(e.repairCityTenantHome(building: flats))
        if status.monthsLeft > GameEngine.tenantNoticeMonths {
            XCTAssertTrue(e.giveCityTenantNotice(building: flats))
            XCTAssertEqual(try XCTUnwrap(e.cityTenantStatus(building: flats)).monthsLeft, GameEngine.tenantNoticeMonths)
        }
        XCTAssertFalse(e.giveCityTenantNotice(building: flats))
    }
}
