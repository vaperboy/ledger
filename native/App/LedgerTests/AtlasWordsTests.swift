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

    func testTheLinkToInsurerAndLawFirmSaysWhatItDoes() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ledger/Features/Insurance/AtlasApp.swift")
        let atlas = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(atlas.contains("\"Choose who protects you\""))
        XCTAssertFalse(atlas.contains("law firm and IT"))
    }

    @MainActor
    func testAnUncoveredRiskWithoutAPriceStillSaysSo() {
        XCTAssertEqual(AtlasSummary.uncoveredPrice(nil, "", nil), "Not covered")
        XCTAssertEqual(AtlasSummary.uncoveredPrice(120, "Pays for fire.", "£120"), "Not covered. From £120 a week. Pays for fire.")
    }

    @MainActor
    func testTheClaimStepsAreTheOnesInTheMockup() {
        XCTAssertEqual(AtlasClaimCard.names, ["Sent", "Checked", "Approved", "Paid"])
    }
}
