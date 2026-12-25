import XCTest
import GameCore
@testable import Businesses

final class EquipmentRiskTests: XCTestCase {
    func testAWornMachineIsMoreLikelyToBreakAndKeptRecordsLowerTheRisk() {
        let week = 10
        let plain = JSONValue.object(["rel": 1])
        let kept = JSONValue.object(["rel": 1, "kr": true])
        let new = EquipmentUnits.machineBreakChance(plain, condition: 1, week: week)
        XCTAssertEqual(new, 0.0035, accuracy: 0.000001)
        XCTAssertEqual(EquipmentUnits.machineBreakChance(plain, condition: 0.5, week: week), 0.0035 * 2.5, accuracy: 0.000001)
        XCTAssertLessThan(EquipmentUnits.machineBreakChance(kept, condition: 1, week: week), new)
    }

    func testAVehicleRisksMoreWithDistance() {
        let near = JSONValue.object(["rel": 1, "km": 0])
        let far = JSONValue.object(["rel": 1, "km": 600000])
        XCTAssertEqual(EquipmentUnits.vehicleBreakChance(far, condition: 1, week: 1), 2 * EquipmentUnits.vehicleBreakChance(near, condition: 1, week: 1), accuracy: 0.000001)
    }

    func testTheChanceOverSeveralWeeksAddsUp() {
        XCTAssertEqual(EquipmentUnits.chance(0.1, over: 1), 0.1, accuracy: 0.000001)
        XCTAssertEqual(EquipmentUnits.chance(0.1, over: 2), 0.19, accuracy: 0.000001)
        XCTAssertEqual(EquipmentUnits.chance(0.1, over: 0), 0)
    }
}
