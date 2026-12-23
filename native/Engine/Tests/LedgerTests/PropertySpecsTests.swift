import XCTest
import GameCore
import Countries
@testable import Property

final class PropertySpecsTests: XCTestCase {
    private let tuning = PropertyTuning.bundled

    func testEveryKindHasASpecUsingOnlyTheSevenMaterials() {
        let allowed = Set(GoodID.buildingMaterials.map(\.rawValue))
        for kind in BuildingKind.allCases {
            let spec = tuning.spec(for: kind)
            XCTAssertFalse(spec.materialsPerFloor.isEmpty, "\(kind)")
            XCTAssertTrue(Set(spec.materialsPerFloor.keys).isSubset(of: allowed), "\(kind)")
            XCTAssertLessThanOrEqual(spec.floorsMin, spec.floorsMax)
            XCTAssertGreaterThan(spec.plotSizeM2, 0)
            XCTAssertGreaterThan(spec.crewSize, 0)
            XCTAssertGreaterThan(spec.capacity.capacity(floors: spec.floorsMin), 0, "\(kind)")
        }
        XCTAssertEqual(Set(tuning.materialPrices.keys), allowed)
    }

    func testOnlyTheCasinoNeedsALicenceAndItWaitsLongest() {
        for kind in BuildingKind.allCases {
            let permit = tuning.spec(for: kind).permit
            XCTAssertEqual(permit.kind == .licence, kind == .casino, "\(kind)")
        }
        let casinoWeeks = tuning.spec(for: .casino).permit.baseWeeks
        for kind in BuildingKind.allCases where kind != .casino {
            XCTAssertLessThan(tuning.spec(for: kind).permit.baseWeeks, casinoWeeks)
        }
    }

    func testCapacityUnitsMatchTheKind() {
        XCTAssertEqual(tuning.spec(for: .apartments).capacity.unit, .homes)
        XCTAssertEqual(tuning.spec(for: .hotel).capacity.unit, .rooms)
        XCTAssertEqual(tuning.spec(for: .parking).capacity.unit, .parkingSpaces)
        XCTAssertEqual(tuning.spec(for: .dataCentre).capacity.unit, .racks)
        XCTAssertEqual(tuning.spec(for: .office).capacity.unit, .squareMetres)
    }

    func testTallerBuildingsCostMoreTakeLongerAndHoldMore() {
        let low = ConstructionPlanner.plan(kind: .apartments, scope: .newBuilding(floors: 3), luxury: 1, country: "US", tuning: tuning)
        let high = ConstructionPlanner.plan(kind: .apartments, scope: .newBuilding(floors: 9), luxury: 1, country: "US", tuning: tuning)
        XCTAssertGreaterThan(high.buildCost, low.buildCost * 2)
        XCTAssertGreaterThan(high.weeks, low.weeks)
        let spec = tuning.spec(for: .apartments)
        XCTAssertGreaterThan(spec.capacity.capacity(floors: 9), spec.capacity.capacity(floors: 3))
    }

    func testLuxuryRaisesCostAndTime() {
        let plain = ConstructionPlanner.plan(kind: .mansion, scope: .newBuilding(floors: 2), luxury: 1, country: "US", tuning: tuning)
        let fancy = ConstructionPlanner.plan(kind: .mansion, scope: .newBuilding(floors: 2), luxury: 3, country: "US", tuning: tuning)
        XCTAssertGreaterThan(fancy.buildCost, plain.buildCost * 1.5)
        XCTAssertGreaterThan(fancy.weeks, plain.weeks)
    }

    func testPermitWaitDiffersByCountry() {
        let fast = ConstructionPlanner.plan(kind: .hotel, scope: .newBuilding(floors: 5), luxury: 1, country: "AE", tuning: tuning)
        let slow = ConstructionPlanner.plan(kind: .hotel, scope: .newBuilding(floors: 5), luxury: 1, country: "DE", tuning: tuning)
        let unknown = ConstructionPlanner.plan(kind: .hotel, scope: .newBuilding(floors: 5), luxury: 1, country: "ZZ", tuning: tuning)
        XCTAssertLessThan(fast.permitWeeks, unknown.permitWeeks)
        XCTAssertGreaterThan(slow.permitWeeks, unknown.permitWeeks)
    }

    func testCostsAreSensibleForEveryKind() {
        for kind in BuildingKind.allCases {
            let spec = tuning.spec(for: kind)
            let plan = ConstructionPlanner.plan(kind: kind, scope: .newBuilding(floors: spec.floorsMin), luxury: 1, country: "US", tuning: tuning)
            XCTAssertGreaterThan(plan.buildCost, 1_000_000, "\(kind)")
            XCTAssertLessThan(plan.buildCost, 120_000_000, "\(kind)")
            XCTAssertGreaterThanOrEqual(plan.weeks, 16, "\(kind)")
            XCTAssertLessThanOrEqual(plan.weeks, 110, "\(kind)")
        }
    }

    func testBuildTimesAreRealistic() {
        func weeks(_ kind: BuildingKind, _ floors: Int) -> Int {
            ConstructionPlanner.plan(kind: kind, scope: .newBuilding(floors: floors), luxury: 1, country: "US", tuning: tuning).weeks
        }
        XCTAssertTrue((14...22).contains(weeks(.house, 1)))
        XCTAssertTrue((38...56).contains(weeks(.apartments, 6)))
        XCTAssertTrue((52...104).contains(weeks(.hotel, 5)))
        XCTAssertTrue((52...104).contains(weeks(.factory, 2)))
        XCTAssertTrue((90...125).contains(weeks(.casino, 2)))
    }

    func testUpgradeScopesAreSmallerThanANewBuilding() {
        let fresh = ConstructionPlanner.plan(kind: .hotel, scope: .newBuilding(floors: 5), luxury: 1, country: "US", tuning: tuning)
        let floor = ConstructionPlanner.plan(kind: .hotel, scope: .addFloors(count: 1), luxury: 1, country: "US", tuning: tuning)
        let rooms = ConstructionPlanner.plan(kind: .hotel, scope: .addRooms(count: 6), luxury: 1, country: "US", tuning: tuning)
        let luxury = ConstructionPlanner.plan(kind: .hotel, scope: .raiseLuxury(floors: 5, from: 1), luxury: 2, country: "US", tuning: tuning)
        XCTAssertLessThan(floor.buildCost, fresh.buildCost)
        XCTAssertLessThan(rooms.buildCost, floor.buildCost)
        XCTAssertNil(rooms.permit)
        XCTAssertNil(luxury.permit)
        XCTAssertNotNil(floor.permit)
        XCTAssertGreaterThan(luxury.buildCost, 0)
    }

    func testPlotSizeAndFloorsGateNewProjects() {
        let small = Plot(id: 1, country: "US", city: "x", district: "d", sizeM2: 300, price: 1)
        XCTAssertNil(ConstructionCompletion.newProject(id: 1, owner: .player("me"), plot: small, kind: .casino, floors: 2, luxury: 1, mode: .selfManaged))
        XCTAssertNil(ConstructionCompletion.newProject(id: 1, owner: .player("me"), plot: small, kind: .house, floors: 5, luxury: 1, mode: .selfManaged))
        XCTAssertNil(ConstructionCompletion.newProject(id: 1, owner: .player("me"), plot: small, kind: .house, floors: 1, luxury: 4, mode: .selfManaged))
        XCTAssertNotNil(ConstructionCompletion.newProject(id: 1, owner: .player("me"), plot: small, kind: .house, floors: 2, luxury: 2, mode: .selfManaged))
    }

    func testEveryCountryCodeInTheBuildingDataExistsInTheCountryData() throws {
        let book = try CountryBook.bundled()
        for code in tuning.permits.countryMultiplier.keys {
            XCTAssertNotNil(book[code], code)
        }
    }
}
