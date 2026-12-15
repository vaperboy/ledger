import XCTest
@testable import Ledger

@MainActor
final class SectionSlideTests: XCTestCase {
    func testDirectionFollowsIndexOrder() {
        let items: [String] = ["a", "b", "c", "d"]
        XCTAssertEqual(MBSlideDirection.between(items, from: "a", to: "c"), .forward)
        XCTAssertEqual(MBSlideDirection.between(items, from: "d", to: "b"), .backward)
        XCTAssertEqual(MBSlideDirection.between(items, from: "b", to: "b"), .none)
        XCTAssertEqual(MBSlideDirection.between(items, from: "a", to: "z"), .none)
    }

    func testSignsPointTowardTheNewSide() {
        XCTAssertEqual(MBSlideDirection.forward.sign, 1)
        XCTAssertEqual(MBSlideDirection.backward.sign, -1)
        XCTAssertEqual(MBSlideDirection.none.sign, 0)
    }

    func testStepNeverWraps() {
        let items: [Int] = [1, 2, 3]
        XCTAssertNil(MBSlideDirection.step(items, from: 3, forward: true))
        XCTAssertNil(MBSlideDirection.step(items, from: 1, forward: false))
        XCTAssertEqual(MBSlideDirection.step(items, from: 2, forward: true), 3)
        XCTAssertEqual(MBSlideDirection.step(items, from: 2, forward: false), 1)
    }

    func testSwipeRuleNeedsALongMostlyHorizontalDrag() {
        XCTAssertEqual(MBSwipeRule.forward(width: -90, height: 10), true)
        XCTAssertEqual(MBSwipeRule.forward(width: 90, height: 10), false)
        XCTAssertNil(MBSwipeRule.forward(width: 40, height: 0))
        XCTAssertNil(MBSwipeRule.forward(width: 90, height: 80))
    }

    func testMarketplaceAndAuctionsSlideTowardTheirNeighbour() {
        let selection = PhoneTabSelection(.buy)
        selection.marketMode = .trade
        XCTAssertLessThan(selection.rank(.buy), selection.rank(.auctions))
        selection.marketMode = .buy
        XCTAssertLessThan(selection.rank(.buy), selection.rank(.auctions))
        selection.marketMode = .deals
        XCTAssertGreaterThan(selection.rank(.buy), selection.rank(.auctions))
        selection.marketMode = .sell
        XCTAssertGreaterThan(selection.rank(.buy), selection.rank(.auctions))
    }

    func testOpeningASectionSetsTheTabAndMode() {
        let selection = PhoneTabSelection(.buy)
        selection.open(.auctions)
        XCTAssertEqual(selection.tab, .auctions)
        selection.open(.deals)
        XCTAssertEqual(selection.tab, .buy)
        XCTAssertEqual(selection.marketMode, .deals)
    }

    func testSectionScreensShareTheSlideStage() throws {
        let root: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        let wired: [String] = [
            "Design/Components/MBPager.swift",
            "Features/Phone/PhoneTabHost.swift",
            "Features/Companies/ProjectsTabs.swift",
            "Features/Season/SeasonTrackSection.swift",
            "Features/Companies/ManagerSheet.swift",
            "Features/Profile/WardrobeView.swift",
        ]
        for path in wired {
            let text: String = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            XCTAssertTrue(text.contains("MBSlideStage"), path)
        }
    }

    func testEveryPagedScreenUsesTheSharedPager() throws {
        let root: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features")
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        var offenders: [String] = []
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text: String = try String(contentsOf: url, encoding: .utf8)
            if text.contains("TabView(selection") && text.contains("indexDisplayMode: .never") { offenders.append(url.lastPathComponent) }
        }
        XCTAssertEqual(offenders, [])
    }
}
