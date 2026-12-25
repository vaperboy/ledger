import XCTest
@testable import Ledger

final class PermissionTextTests: XCTestCase {
    func testEveryPermissionTheAppCanTriggerHasItsOwnText() {
        for key in ["NSPhotoLibraryAddUsageDescription"] {
            let text = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
            XCTAssertFalse(text.isEmpty, key)
            XCTAssertFalse(text.contains("Ledger"), key)
        }
        XCTAssertNil(Bundle.main.object(forInfoDictionaryKey: "NSUserTrackingUsageDescription"))
    }
}
