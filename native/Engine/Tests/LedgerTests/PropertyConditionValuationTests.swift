import XCTest
import GameCore
@testable import Property

final class PropertyConditionValuationTests: XCTestCase {
    private let tuning = PropertyTuning.bundled
    private let plot = Plot(id: 1, country: "US", city: "x", district: "d", sizeM2: 600, price: 200_000)

    private func apartments(condition: Double = 100, luxury: Int = 1) -> Building {
        Building(id: 9, owner: .player("me"), kind: .apartments, plot: plot, floors: 5, luxury: luxury, buildCost: 1_000_000, condition: condition)
    }

    func testConditionDecaysWithoutUpkeep() {
        var b = apartments()
        for _ in 0..<52 { b = BuildingCondition.weekly(b, upkeepSpend: 0, tuning: tuning).0 }
        XCTAssertLessThan(b.condition, 90)
        XCTAssertGreaterThan(b.condition, 70)
    }

    func testFullUpkeepRestoresAndCostsMoney() {
        let full = BuildingCondition.fullUpkeepWeekly(kind: .apartments, floors: 5, luxury: 1, tuning: tuning)
        let (next, effects) = BuildingCondition.weekly(apartments(condition: 60), upkeepSpend: full, tuning: tuning)
        XCTAssertGreaterThan(next.condition, 60)
        XCTAssertEqual(effects, [.pay(full, .upkeep)])
    }

    func testHalfUpkeepRoughlyHoldsConditionAndMoreUpkeepNeverExceedsFull() {
        let full = BuildingCondition.fullUpkeepWeekly(kind: .apartments, floors: 5, luxury: 1, tuning: tuning)
        let half = BuildingCondition.weekly(apartments(condition: 60), upkeepSpend: full / 2, tuning: tuning).0.condition
        let over = BuildingCondition.weekly(apartments(condition: 60), upkeepSpend: full * 5, tuning: tuning).0.condition
        let exact = BuildingCondition.weekly(apartments(condition: 60), upkeepSpend: full, tuning: tuning).0.condition
        XCTAssertEqual(half, 60, accuracy: 0.5)
        XCTAssertEqual(over, exact, accuracy: 1e-9)
    }

    func testConditionStaysBetweenZeroAndHundredAndWarnsWhenRunDown() {
        let full = BuildingCondition.fullUpkeepWeekly(kind: .apartments, floors: 5, luxury: 1, tuning: tuning)
        XCTAssertEqual(BuildingCondition.weekly(apartments(), upkeepSpend: full, tuning: tuning).0.condition, 100)
        XCTAssertEqual(BuildingCondition.weekly(apartments(condition: 0), upkeepSpend: 0, tuning: tuning).0.condition, 0)
        let edge = apartments(condition: tuning.district.runDownBelow + 0.1)
        XCTAssertTrue(BuildingCondition.weekly(edge, upkeepSpend: 0, tuning: tuning).1.hasNotice(.conditionLow))
    }

    func testLuxuryAndSizeRaiseUpkeep() {
        let plain = BuildingCondition.fullUpkeepWeekly(kind: .hotel, floors: 4, luxury: 1, tuning: tuning)
        XCTAssertGreaterThan(BuildingCondition.fullUpkeepWeekly(kind: .hotel, floors: 8, luxury: 1, tuning: tuning), plain)
        XCTAssertGreaterThan(BuildingCondition.fullUpkeepWeekly(kind: .hotel, floors: 4, luxury: 3, tuning: tuning), plain)
    }

    func testConditionFactorsRiseWithCondition() {
        XCTAssertLessThan(BuildingCondition.rentFactor(20, tuning: tuning), BuildingCondition.rentFactor(90, tuning: tuning))
        XCTAssertLessThan(BuildingCondition.guestFactor(20, tuning: tuning), BuildingCondition.guestFactor(90, tuning: tuning))
        XCTAssertLessThan(BuildingCondition.valueFactor(20, tuning: tuning), BuildingCondition.valueFactor(90, tuning: tuning))
        XCTAssertEqual(BuildingCondition.guestFactor(100, tuning: tuning), 1, accuracy: 1e-9)
    }

    func testValueFallsWithConditionAndRisesWithLuxuryAndDistrict() {
        let base = BuildingValuation.value(apartments(), districtIndex: 1, tuning: tuning)
        XCTAssertLessThan(BuildingValuation.value(apartments(condition: 30), districtIndex: 1, tuning: tuning).building, base.building)
        XCTAssertGreaterThan(BuildingValuation.value(apartments(luxury: 3), districtIndex: 1, tuning: tuning).building, base.building)
        XCTAssertGreaterThan(BuildingValuation.value(apartments(), districtIndex: 1.5, tuning: tuning).total, base.total)
        XCTAssertLessThan(BuildingValuation.value(apartments(), districtIndex: 0.6, tuning: tuning).total, base.total)
    }

    func testNewBuildingIsWorthItsBuildCostPlusLand() {
        let value = BuildingValuation.value(apartments(), districtIndex: 1, tuning: tuning)
        XCTAssertEqual(value.building, 1_000_000, accuracy: 1)
        XCTAssertEqual(value.land, 200_000, accuracy: 1)
        XCTAssertEqual(value.total, value.building + value.land, accuracy: 0.001)
    }
}
