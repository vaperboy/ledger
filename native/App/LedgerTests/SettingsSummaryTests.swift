import XCTest
@testable import Ledger

@MainActor
final class SettingsSummaryTests: XCTestCase {
    func testEveryNotificationTypeHasOneRow() {
        let listed: [PushCategory] = SettingsAlertSection.allCases.flatMap { $0.categories }
        XCTAssertEqual(listed.count, PushCategory.allCases.count)
        XCTAssertEqual(Set(listed), Set(PushCategory.allCases))
    }

    func testQuietHoursComeFromThePushPlan() {
        XCTAssertEqual(SettingsAlertSection.clock(8), "08:00")
        XCTAssertEqual(SettingsAlertSection.quietHours, "22:00 to 08:00")
    }
}
