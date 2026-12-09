import XCTest
import GameCore
@testable import Property

final class PropertyTenantsTests: XCTestCase {
    private let tuning = PropertyTuning.bundled
    private let plot = Plot(id: 1, country: "US", city: "x", district: "d", sizeM2: 600, price: 200_000)

    private func flats(condition: Double = 100, luxury: Int = 1) -> Building {
        Building(id: 5, owner: .player("me"), kind: .apartments, plot: plot, floors: 5, luxury: luxury, buildCost: 1_000_000, condition: condition)
    }

    private func occupancy(_ building: Building, rentShare: Double, index: Double = 1) -> Double {
        let fair = TownTenants.fairRentPerUnit(building, districtIndex: index, tuning: tuning)
        return TownTenants.targetOccupancy(building, rentPerUnit: fair * rentShare, districtIndex: index, tuning: tuning)
    }

    func testFairRentRisesWithLuxuryAndDistrict() {
        let base = TownTenants.fairRentPerUnit(flats(), districtIndex: 1, tuning: tuning)
        XCTAssertGreaterThan(TownTenants.fairRentPerUnit(flats(luxury: 3), districtIndex: 1, tuning: tuning), base)
        XCTAssertGreaterThan(TownTenants.fairRentPerUnit(flats(), districtIndex: 1.4, tuning: tuning), base)
        XCTAssertGreaterThan(TownTenants.fairRentPerUnit(flats(), districtIndex: 1, cityRentLevel: 1.5, tuning: tuning), base)
    }

    func testFairRentFillsMostUnitsAndHighRentEmptiesThem() {
        XCTAssertGreaterThan(occupancy(flats(), rentShare: 1), 0.8)
        XCTAssertLessThan(occupancy(flats(), rentShare: 2), 0.2)
        XCTAssertGreaterThan(occupancy(flats(), rentShare: 0.6), occupancy(flats(), rentShare: 1))
        XCTAssertLessThanOrEqual(occupancy(flats(), rentShare: 0.05), tuning.tenants.maxOccupancy)
    }

    func testRunDownBuildingsFillLess() {
        XCTAssertLessThan(occupancy(flats(condition: 20), rentShare: 1.1), occupancy(flats(condition: 100), rentShare: 1.1))
    }

    func testLuxuryAttractsTenantsAtItsOwnFairRent() {
        XCTAssertGreaterThanOrEqual(occupancy(flats(luxury: 3), rentShare: 1.3), occupancy(flats(luxury: 1), rentShare: 1.3))
    }

    func testOccupancyMovesTowardTargetOverWeeks() throws {
        var b = try XCTUnwrap(TownTenants.startRenting(flats(), districtIndex: 1, tuning: tuning))
        for _ in 0..<20 { b = TownTenants.weekly(b, districtIndex: 1, tuning: tuning) }
        guard case .rentedToTown(let tenancy) = b.use else { return XCTFail("not rented") }
        XCTAssertGreaterThan(tenancy.occupancy, 0.8)
        XCTAssertLessThanOrEqual(tenancy.occupancy, tuning.tenants.maxOccupancy)
    }

    func testMonthlyRentEqualsRentTimesOccupiedUnits() {
        var b = flats()
        b.use = .rentedToTown(TownTenancy(rentPerUnitMonthly: 500, occupancy: 0.5))
        XCTAssertEqual(TownTenants.monthlyRent(b, tuning: tuning), [.receive(500 * 20 * 0.5, .rentIncome)])
    }

    func testNoRentUnlessRentedToTheTown() {
        for use in [BuildingUse.empty, .ownerLivesIn, .usedByBusiness(3), .rentedToPlayer(tenant: "ann")] {
            var b = flats()
            b.use = use
            XCTAssertEqual(TownTenants.monthlyRent(b, tuning: tuning), [])
            XCTAssertEqual(TownTenants.weekly(b, districtIndex: 1, tuning: tuning), b)
        }
    }

    func testOnlyHomesOfficesShopsAndParkingCanBeRentedToTheTown() {
        let rentable: Set<BuildingKind> = [.house, .apartments, .mansion, .office, .shop, .parking]
        for kind in BuildingKind.allCases {
            XCTAssertEqual(BuildingUse.isAllowed(.rentedToTown(TownTenancy(rentPerUnitMonthly: 1)), for: kind, tuning: tuning), rentable.contains(kind), "\(kind)")
        }
    }

    func testOnlyHomesCanBeLivedInByTheOwner() {
        var factory = Building(id: 1, owner: .player("me"), kind: .factory, plot: plot, floors: 1, buildCost: 1)
        XCTAssertFalse(factory.setUse(.ownerLivesIn, tuning: tuning))
        XCTAssertTrue(factory.setUse(.usedByBusiness(2), tuning: tuning))
        var house = Building(id: 2, owner: .player("me"), kind: .house, plot: plot, floors: 1, buildCost: 1)
        XCTAssertTrue(house.setUse(.ownerLivesIn, tuning: tuning))
        XCTAssertTrue(house.setUse(.rentedToPlayer(tenant: "ann"), tuning: tuning))
        XCTAssertTrue(house.setUse(.empty, tuning: tuning))
        XCTAssertNil(TownTenants.startRenting(factory, districtIndex: 1, tuning: tuning))
    }

    func testOfficesShopsAndParkingEarnRentPerSpaceOrMetre() throws {
        for kind in [BuildingKind.office, .shop, .parking] {
            let b = Building(id: 1, owner: .player("me"), kind: kind, plot: plot, floors: 2, buildCost: 500_000)
            var rented = try XCTUnwrap(TownTenants.startRenting(b, districtIndex: 1, tuning: tuning))
            for _ in 0..<20 { rented = TownTenants.weekly(rented, districtIndex: 1, tuning: tuning) }
            XCTAssertGreaterThan(TownTenants.monthlyRent(rented, tuning: tuning).total(received: .rentIncome), 0, "\(kind)")
        }
    }
}
