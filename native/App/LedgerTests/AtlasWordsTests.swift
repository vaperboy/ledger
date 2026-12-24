import XCTest
@testable import Ledger

final class AtlasWordsTests: XCTestCase {
    func testTheHeadlineSaysHowManyRisksOneCompanyIsCoveredFor() {
        XCTAssertEqual(AtlasSummary.headline("Harbour Coffee", covered: 3, of: 4), "Harbour Coffee is covered for 3 of 4 risks")
        XCTAssertEqual(AtlasSummary.headline("Harbour Coffee", covered: 4, of: 4), "Harbour Coffee is covered for all 4 risks")
    }

    func testTheLineUnderItPricesAllCovers() {
        XCTAssertEqual(AtlasSummary.priceLine(weekly: "£186", covered: 3), "£186 a week for all three")
        XCTAssertEqual(AtlasSummary.priceLine(weekly: "£92", covered: 1), "£92 a week for one cover")
        XCTAssertEqual(AtlasSummary.priceLine(weekly: "£0", covered: 0), "Nothing is covered yet")
    }

    func testTheRenewalIsSaidInWeeksAndThenInDays() {
        XCTAssertEqual(AtlasSummary.renewalText(today: 100, day: 163), "renews in 9 weeks")
        XCTAssertEqual(AtlasSummary.renewalText(today: 100, day: 105), "renews in 5 days")
        XCTAssertEqual(AtlasSummary.renewalText(today: 100, day: 100), "renews today")
    }

    @MainActor
    func testTheClaimStepsAreTheOnesInTheMockup() {
        XCTAssertEqual(AtlasClaimCard.names, ["Sent", "Checked", "Approved", "Paid"])
    }
}
