import XCTest
@testable import Ledger

@MainActor
final class FramePacingTests: XCTestCase {

    func testTapsAreBlockedForAtMostAThirdOfASecondAfterNavigation() {
        XCTAssertLessThanOrEqual(MBInputGate.settle, 0.3)
    }

    func testParkedAmbientNeverRunsLoops() {
        XCTAssertFalse(MBAmbient.parked.isRunning)
        XCTAssertFalse(MBAmbient.parked.sceneActive)
    }

    func testNavigationCurvesStayQuick() {
        XCTAssertLessThanOrEqual(MBMotion.sheetOutSeconds, 0.5)
        XCTAssertLessThanOrEqual(MBMotion.stagger * Double(MBMotion.staggerSteps), 0.2)
    }

    func testParkedAmbientIsNotTheSharedOne() {
        XCTAssertFalse(MBAmbient.parked === MBAmbient.shared)
    }
}
