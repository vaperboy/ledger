import XCTest
@testable import Ledger

@MainActor
final class SectionSlideTests: XCTestCase {
    private var sources: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
    }

    func testMainTabOrderIsBuildGroupHomePhoneStore() {
        XCTAssertEqual(MBTabOrder.barOrder, [.build, .group, .company, .phone, .custom])
    }

    func testInPageSectionsSlideFromTheSideOfTheNewOne() {
        let items: [Int] = [0, 1, 2]
        XCTAssertEqual(MBSectionSlide<Int>.edge(from: 0, to: 2, items: items), .trailing)
        XCTAssertEqual(MBSectionSlide<Int>.edge(from: 2, to: 1, items: items), .leading)
        XCTAssertEqual(MBSectionSlide<Int>.edge(from: nil, to: 1, items: items), .trailing)
    }

    func testPageProgressIsSharedPerSelectionTypeAndIgnoresNoise() {
        let one = MBPageProgress.channel(Int.self)
        XCTAssertTrue(one === MBPageProgress.channel(Int.self))
        XCTAssertFalse(one === MBPageProgress.channel(String.self))
        one.report(1.5)
        one.report(1.50001)
        XCTAssertEqual(one.fraction, 1.5)
        one.report(nil)
        XCTAssertNil(one.fraction)
    }

    func testOpeningASectionSetsTheTabAndMode() {
        let selection = PhoneTabSelection(.buy)
        selection.open(.auctions)
        XCTAssertEqual(selection.tab, .auctions)
        selection.open(.deals)
        XCTAssertEqual(selection.tab, .buy)
        XCTAssertEqual(selection.marketMode, .deals)
    }

    func testAuctionsAreASectionOfTheMarketplaceInOrder() {
        XCTAssertEqual(MarketSection.shown(auctionsOpen: true), [.browse, .auctions, .bargains, .deals, .sell, .mine])
        XCTAssertEqual(MarketSection.shown(auctionsOpen: false), [.browse, .bargains, .deals, .sell, .mine])
        XCTAssertEqual(MarketSection.step(from: .browse, forward: true, shown: MarketSection.shown(auctionsOpen: true)), .auctions)
        XCTAssertEqual(MarketSection.step(from: .deals, forward: false, shown: MarketSection.shown(auctionsOpen: true)), .bargains)
    }

    func testPhoneHostNoLongerSwapsToASeparateAuctionsScreen() throws {
        let text: String = try String(contentsOf: sources.appendingPathComponent("Features/Phone/PhoneTabHost.swift"), encoding: .utf8)
        XCTAssertFalse(text.contains("AuctionsApp()"))
        let market: String = try String(contentsOf: sources.appendingPathComponent("Features/Marketplace/MarketplaceApp.swift"), encoding: .utf8)
        XCTAssertTrue(market.contains("AuctionsApp("))
    }

    func testNoPushStageOrSwipeOverlayRemains() throws {
        let walker = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
        var offenders: [String] = []
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text: String = try String(contentsOf: url, encoding: .utf8)
            if text.contains("MBSlideStage") || text.contains("mbSectionSwipe") { offenders.append(url.lastPathComponent) }
        }
        XCTAssertEqual(offenders, [])
    }

    func testEveryPagedScreenUsesTheSharedPager() throws {
        let root: URL = sources.appendingPathComponent("Features")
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
