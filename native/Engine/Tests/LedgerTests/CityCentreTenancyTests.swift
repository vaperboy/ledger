import XCTest
import GameCore
import Businesses
import Countries
import Property
@testable import Simulation

final class CityCentreTenancyTests: XCTestCase {
    private func cafe() throws -> (engine: GameEngine, company: Int, tenancy: CityTenancy) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let company = try XCTUnwrap(e.state.company(id))
        let read = try XCTUnwrap(e.cityMap(cityID: company.cityID))
        let spot = try XCTUnwrap(read.places.first { $0.place.floorM2 > 0 && $0.status == .free })
        let tenancy = CityTenancy(placeID: spot.id, unit: 1, companyKey: "own.\(id)", name: "North Mall", address: spot.place.address,
                                  country: company.countryCode, city: company.cityID, m2: 90, rent: 4_000, occupied: 1, anchored: false)
        return (e, id, tenancy)
    }

    private func refreshed(_ engine: GameEngine) -> GameEngine {
        var out = engine
        out.update { s, d, _ in s.refreshCityFootfall(companies: Array(s.companies.indices), data: d, engine: engine) }
        return out
    }

    func testRentingAUnitMovesTheBusinessIntoTheCentre() throws {
        var (e, id, tenancy) = try cafe()
        e.syncCityTenancies([tenancy])
        let premises = e.state.premises(ofBusiness: id)
        XCTAssertEqual(premises.squareMetres, 90)
        XCTAssertEqual(premises.monthlyRent, 0)
        XCTAssertEqual(premises.title, "North Mall, " + tenancy.address)
        var again = e
        again.syncCityTenancies([tenancy])
        XCTAssertEqual(again.state, e.state)
    }

    func testAnAnchorAndNeighboursBringMoreCustomers() throws {
        var (alone, id, tenancy) = try cafe()
        alone.syncCityTenancies([tenancy])
        var busy = alone
        tenancy.occupied = 4
        tenancy.anchored = true
        busy.syncCityTenancies([tenancy])
        let quiet = try XCTUnwrap(refreshed(alone).state.company(id)).value(CompanyKey.cityFootfall).double
        let crowded = try XCTUnwrap(refreshed(busy).state.company(id)).value(CompanyKey.cityFootfall).double
        XCTAssertEqual(crowded / quiet, 1.31, accuracy: 0.01)
    }

    func testLeavingTheCentreFreesTheBusiness() throws {
        var (e, id, tenancy) = try cafe()
        e.syncCityTenancies([tenancy])
        e.syncCityTenancies([])
        XCTAssertFalse(e.state.premises(ofBusiness: id).hasPlace)
        XCTAssertTrue(try XCTUnwrap(e.state.company(id)).value(CompanyKey.cityCentre).isNull)
    }
}

final class CityVentureReadTests: XCTestCase {
    private func venture(status: CityVenture.Status) -> CityVenture {
        CityVenture(id: "v", placeID: "NO.oslo.1.4.0.0", address: "Road 1", kind: .apartments, floors: 4, status: status, cost: 10_000_000, builderFee: 1_200_000,
                    loan: 11_200_000, landValue: 4_000_000, role: .lender, builderSigned: true, lenderSigned: false)
    }

    func testOfferDaysAndExampleSale() {
        var open = venture(status: .open)
        XCTAssertNil(open.daysOpen(now: 0))
        open.closesAt = 6 * 86_400 - 60
        XCTAssertEqual(open.daysOpen(now: 0), 6)
        XCTAssertEqual(open.exampleSale, 18_000_000)
        XCTAssertNil(open.builtShare(now: 0))
    }

    func testBuiltShare() {
        var building = venture(status: .building)
        building.buildingAt = 100
        building.readyAt = 300
        XCTAssertEqual(building.builtShare(now: 200), 0.5)
        XCTAssertEqual(building.builtShare(now: 900), 1)
    }
}
