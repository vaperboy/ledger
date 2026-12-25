import XCTest
@testable import Ledger

@MainActor
final class GroupFaultsTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ledger").appendingPathComponent(path)
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testNoGroupPageCountsOnlyTheCalendarMonth() throws {
        for path in ["Features/Group/GroupHome.swift", "Features/Group/GroupTabs.swift", "Features/Group/GroupEntityPage.swift",
                     "Features/JointVentures/PartnersPage.swift"] {
            let text = try source(path)
            XCTAssertFalse(text.contains("?.month.sales"), path)
            XCTAssertFalse(text.contains("?.month.estimatedProfit"), path)
        }
    }

    func testAProfitOfNothingIsNeitherGainNorLoss() {
        XCTAssertEqual(GroupTreemap.profitTone(0), 0)
        XCTAssertEqual(GroupTreemap.profitTone(10), 1)
        XCTAssertEqual(GroupTreemap.profitTone(-10), -1)
    }

    func testTheCompanyPictureGrowsWithLargeTextUpToACap() {
        XCTAssertGreaterThan(GroupTreemap.stackedPicture(scale: 2.6).width, GroupTreemap.stackedPicture(scale: 1.4).width)
        XCTAssertEqual(GroupTreemap.stackedPicture(scale: 5), CGSize(width: 112, height: 88))
    }

    func testHowPartnersWorkIsFourShortLines() {
        XCTAssertEqual(PartnersPage.rules.count, 4)
        for line in PartnersPage.rules {
            XCTAssertLessThanOrEqual(line.count, 110, line)
            XCTAssertFalse(line.contains("abstain"), line)
            XCTAssertFalse(line.contains("dividend policy"), line)
        }
    }

    func testABiggerPlaceThatAddsNothingSaysSo() {
        XCTAssertFalse(OpenStoreWords.bigger(extraPerDay: 0.2, cost: "£19k").contains("0 more served"))
        XCTAssertTrue(OpenStoreWords.bigger(extraPerDay: 0.2, cost: "£19k").hasPrefix("More room will not help yet"))
        XCTAssertTrue(OpenStoreWords.bigger(extraPerDay: 12, cost: "£19k").hasPrefix("12 more served a day."))
    }

    func testTheGroupCompanyPageDrawsTheSameLogoAndBackdrop() throws {
        let text = try source("Features/Group/GroupEntityPage.swift")
        XCTAssertTrue(text.contains("LogoTile("))
        XCTAssertTrue(text.contains("CompanyBackdrop("))
    }
}
