import XCTest
import Foundation
@testable import Businesses
@testable import Simulation

final class DecisionsPayTests: XCTestCase {
    func testUnderpaidStaffGetLessDone() {
        XCTAssertEqual(StaffRoutine.morale(gap: 0), 1)
        XCTAssertLessThan(StaffRoutine.morale(gap: 0.15), 0.92)
        XCTAssertEqual(StaffRoutine.morale(gap: -0.15), 1)
    }
}
