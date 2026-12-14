import XCTest
@testable import Ledger

final class MBConfirmButtonSizesTests: XCTestCase {
    func testCommitButtonIsLargerThanCancel() {
        XCTAssertGreaterThan(MBConfirmButtonSizes.commit.height, MBConfirmButtonSizes.cancel.height)
        XCTAssertGreaterThan(MBConfirmButtonSizes.commit.sidePadding, MBConfirmButtonSizes.cancel.sidePadding)
    }
}
