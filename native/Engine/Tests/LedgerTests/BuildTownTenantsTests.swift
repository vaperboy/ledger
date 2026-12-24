import XCTest
import GameCore
import Finance
import Property
@testable import Simulation

final class BuildTownTenantsTests: XCTestCase {
    func testRentingToTheTownStartsAtTheFairRentAndOccupancyGrowsWeekByWeek() throws {
        var e = try BuildTestSupport.engine()
        let apartments = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 3)
        let rent = try e.setTownRent(building: apartments).get()
        let building = try XCTUnwrap(e.state.building(apartments))
        let city = e.data.countries[e.state.homeCountryCode]!.cities.first { $0.id == BuildTestSupport.cityID(e) }!
        let index = e.state.districtIndex(country: building.plot.country, city: building.plot.city, name: building.plot.district)
        XCTAssertEqual(rent, TownTenants.fairRentPerUnit(building, districtIndex: index, cityRentLevel: BuildTestSupport.rules(e).property.townRentLevel(cityRent: city.rent), tuning: BuildTestSupport.rules(e).property), accuracy: 0.01)
        guard case .rentedToTown(let start) = building.use else { return XCTFail("not rented") }
        XCTAssertEqual(start.occupancy, 0)
        BuildTestSupport.week(&e, count: 1)
        guard case .rentedToTown(let one) = try XCTUnwrap(e.state.building(apartments)).use else { return XCTFail("not rented") }
        BuildTestSupport.week(&e, count: 20)
        guard case .rentedToTown(let many) = try XCTUnwrap(e.state.building(apartments)).use else { return XCTFail("not rented") }
        XCTAssertGreaterThan(one.occupancy, 0)
        XCTAssertGreaterThan(many.occupancy, one.occupancy)
        XCTAssertLessThanOrEqual(many.occupancy, BuildTestSupport.rules(e).property.tenants.maxOccupancy)
    }

    func testMonthlyRentIsUnitsTimesRentTimesOccupancyAndHitsTheAccount() throws {
        var e = try BuildTestSupport.engine()
        let apartments = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 2)
        try e.setTownRent(building: apartments).get()
        BuildTestSupport.week(&e, count: 12)
        let building = try XCTUnwrap(e.state.building(apartments))
        guard case .rentedToTown(let tenancy) = building.use else { return XCTFail("not rented") }
        let cash = e.state.cash
        BuildTestSupport.month(&e)
        let expected = tenancy.rentPerUnitMonthly * Double(building.capacity()) * tenancy.occupancy
        XCTAssertEqual(e.state.cash - cash, expected, accuracy: 1)
        XCTAssertGreaterThan(expected, 0)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testAHighRentScaresTenantsAwayAndALowRentFillsTheBuilding() throws {
        var e = try BuildTestSupport.engine()
        let cheap = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 2)
        let dear = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 2)
        let fair = try e.setTownRent(building: cheap, rentPerUnit: nil).get()
        try e.setTownRent(building: cheap, rentPerUnit: fair * 0.6).get()
        try e.setTownRent(building: dear, rentPerUnit: fair * 2.5).get()
        BuildTestSupport.week(&e, count: 30)
        func occupancy(_ ref: AssetRef) -> Double {
            guard case .rentedToTown(let t) = e.state.building(ref)!.use else { return -1 }
            return t.occupancy
        }
        XCTAssertGreaterThan(occupancy(cheap), 0.85)
        XCTAssertLessThan(occupancy(dear), 0.2)
    }

    func testChangingTheRentKeepsTheOccupancyAndStoppingEmptiesTheBuilding() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        try e.setTownRent(building: house).get()
        BuildTestSupport.week(&e, count: 5)
        guard case .rentedToTown(let before) = e.state.building(house)!.use else { return XCTFail("not rented") }
        try e.setTownRent(building: house, rentPerUnit: before.rentPerUnitMonthly * 1.1).get()
        guard case .rentedToTown(let after) = e.state.building(house)!.use else { return XCTFail("not rented") }
        XCTAssertEqual(after.occupancy, before.occupancy, accuracy: 1e-9)
        XCTAssertEqual(after.rentPerUnitMonthly, before.rentPerUnitMonthly * 1.1, accuracy: 0.001)
        try e.stopTownRent(building: house).get()
        XCTAssertEqual(e.state.building(house)?.use, .empty)
        XCTAssertEqual(e.stopTownRent(building: house).failure, .notAllowedHere)
    }

    func testOnlyRentableBuildingsWithoutABusinessCanBeRentedToTheTown() throws {
        var e = try BuildTestSupport.engine()
        let factory = BuildTestSupport.addBuilding(&e, kind: .factory)
        XCTAssertEqual(e.setTownRent(building: factory).failure, .notRentable)
        let shop = BuildTestSupport.addBuilding(&e, kind: .shop)
        let company = ScenarioTests.start(&e, "cafe")
        try e.assignBusiness(building: shop, businessID: company).get()
        XCTAssertEqual(e.setTownRent(building: shop).failure, .inUseByBusiness)
        XCTAssertEqual(e.setTownRent(building: AssetRef(kind: .building, id: 4_040)).failure, .buildingNotOwned)
        try e.assignBusiness(building: shop, businessID: nil).get()
        XCTAssertNotNil(try? e.setTownRent(building: shop).get())
        XCTAssertEqual(e.assignBusiness(building: shop, businessID: company).failure, .notAllowedHere)
    }

    func testInsuranceCanBeSwitchedButNotDroppedWhileTheBuildingSecuresALoan() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        try e.setInsured(building: house, insured: true).get()
        XCTAssertEqual(e.state.building(house)?.insured, true)
        e.update { s, _, _ in
            var loan = Loan(raw: [:])
            loan.id = s.makeID()
            loan.balance = 50_000
            s.loans.append(loan)
            s.secureLoan(loan.id, on: house)
        }
        XCTAssertEqual(e.setInsured(building: house, insured: false).failure, .securesALoan)
        XCTAssertEqual(e.state.building(house)?.insured, true)
        e.update { s, _, _ in s.loans.removeAll() }
        try e.setInsured(building: house, insured: false).get()
        XCTAssertEqual(e.state.building(house)?.insured, false)
        XCTAssertEqual(e.setInsured(building: AssetRef(kind: .building, id: 1), insured: true).failure, .buildingNotOwned)
    }

    func testAnUninsuredBuildingCannotBeLentOnButAnInsuredOneCan() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        XCTAssertEqual(e.state.lendableRoom(on: house), 0)
        try e.setInsured(building: house, insured: true).get()
        XCTAssertEqual(e.state.lendableRoom(on: house), e.state.buildingValue(house) * LoanSecurityRule.lendingShare, accuracy: 1)
    }
}
