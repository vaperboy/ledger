import XCTest
import GameCore
@testable import Simulation

final class MainLocationTests: XCTestCase {
    func testAssigningABuiltFarmNeverReplacesTheShopAsTheMainLocation() throws {
        var e = try BuildTestSupport.engine()
        let company = ScenarioTests.start(&e, "cafe")
        let shop = try XCTUnwrap(e.state.premisesRecord(ofBusiness: company)).ref
        let before = e.state.premises(ofBusiness: company)
        XCTAssertTrue(before.hasPlace)
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        try e.assignBusiness(building: farm, businessID: company).get()
        XCTAssertEqual(e.state.premisesRecord(ofBusiness: company)?.ref, shop)
        XCTAssertEqual(e.state.premises(ofBusiness: company), before)
        XCTAssertEqual(e.state.locationCount(ofBusiness: company), 2)
        XCTAssertEqual(e.state.holdings.record(shop)?.detail[BuildingDetail.main]?.bool, true)
        XCTAssertNil(e.state.holdings.record(farm)?.detail[BuildingDetail.main])
    }

    func testClosingTheMainLocationPromotesTheOldestRemainingOne() throws {
        var e = try BuildTestSupport.engine()
        let company = ScenarioTests.start(&e, "cafe")
        let shop = try XCTUnwrap(e.state.premisesRecord(ofBusiness: company)).ref
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        try e.assignBusiness(building: farm, businessID: company).get()
        e.update { s, _, _ in s.releaseLocation(shop) }
        XCTAssertEqual(e.state.premisesRecord(ofBusiness: company)?.ref, farm)
        XCTAssertEqual(e.state.holdings.record(farm)?.detail[BuildingDetail.main]?.bool, true)
        XCTAssertNil(e.state.holdings.record(shop)?.detail[BuildingDetail.main])
    }
}
