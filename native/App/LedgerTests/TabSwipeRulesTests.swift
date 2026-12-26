import XCTest
@testable import Ledger

final class TabSwipeRulesTests: XCTestCase {
    func testAThirdOfTheWidthOrAFlickMovesOneTab() {
        XCTAssertEqual(MBTabSwipe.target(at: 0, count: 3, moved: -150, speed: 0, width: 360), 1)
        XCTAssertEqual(MBTabSwipe.target(at: 1, count: 3, moved: 30, speed: 900, width: 360), 0)
        XCTAssertNil(MBTabSwipe.target(at: 1, count: 3, moved: -60, speed: -100, width: 360))
        XCTAssertNil(MBTabSwipe.target(at: 1, count: 3, moved: -60, speed: 900, width: 360))
        XCTAssertNil(MBTabSwipe.target(at: 0, count: 3, moved: 200, speed: 0, width: 360))
        XCTAssertNil(MBTabSwipe.target(at: 2, count: 3, moved: -200, speed: 0, width: 360))
    }

    func testTheLeftEdgeAndUpAndDownAreNotATabSwipe() {
        XCTAssertTrue(MBTabSwipe.starts(velocity: CGPoint(x: -300, y: 40), startX: 200))
        XCTAssertFalse(MBTabSwipe.starts(velocity: CGPoint(x: 300, y: 40), startX: 10))
        XCTAssertFalse(MBTabSwipe.starts(velocity: CGPoint(x: 100, y: 300), startX: 200))
    }

    func testTheHighlightSitsBetweenTwoTabsMidSwipe() {
        let frames: [Int: CGRect] = [0: CGRect(x: 0, y: 0, width: 100, height: 40), 1: CGRect(x: 100, y: 0, width: 60, height: 40)]
        let half = MBTabHighlight.rect(pages: [0, 1], selected: 0, fraction: 0.5, frames: frames)
        XCTAssertEqual(half, CGRect(x: 50, y: 0, width: 80, height: 40))
        XCTAssertEqual(MBTabHighlight.rect(pages: [0, 1], selected: 1, fraction: nil, frames: frames), frames[1])
    }
}
