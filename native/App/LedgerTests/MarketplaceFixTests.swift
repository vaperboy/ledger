import XCTest
import PlayerMarket
@testable import Ledger

final class MarketSectionSwipeTests: XCTestCase {
    func testForwardFromBuyGoesToAuctionsWhenShown() {
        let shown = MarketSection.shown(auctionsOpen: true)
        XCTAssertEqual(MarketSection.step(from: .browse, forward: true, shown: shown), .auctions)
    }

    func testForwardFromBuyGoesToDealsWhenAuctionsHidden() {
        let shown = MarketSection.shown(auctionsOpen: false)
        XCTAssertEqual(MarketSection.step(from: .browse, forward: true, shown: shown), .bargains)
    }

    func testAuctionsMovesToDealsForwardAndBuyBack() {
        let shown = MarketSection.shown(auctionsOpen: true)
        XCTAssertEqual(MarketSection.step(from: .auctions, forward: true, shown: shown), .bargains)
        XCTAssertEqual(MarketSection.step(from: .auctions, forward: false, shown: shown), .browse)
    }

    func testEdgesStop() {
        let shown = MarketSection.shown(auctionsOpen: true)
        XCTAssertNil(MarketSection.step(from: .browse, forward: false, shown: shown))
        XCTAssertNil(MarketSection.step(from: .mine, forward: true, shown: shown))
    }

    func testShownKeepsBarOrder() {
        XCTAssertEqual(MarketSection.shown(auctionsOpen: true), [.browse, .auctions, .bargains, .deals, .sell, .mine])
        XCTAssertEqual(MarketSection.shown(auctionsOpen: false), [.browse, .bargains, .deals, .sell, .mine])
    }
}

final class MarketplaceGoodsRuleTests: XCTestCase {
    func testGoodsAreNotListed() {
        XCTAssertFalse(MarketplaceBridge.isListedInMarketplace(.goods))
    }

    func testEquipmentBuildingsAndPlotsAreListed() {
        let kinds: [ListingKind] = [.equipmentOrVehicle, .buildingForSale, .buildingForRent, .plot]
        for kind in kinds {
            XCTAssertTrue(MarketplaceBridge.isListedInMarketplace(kind))
        }
    }

    func testBuyListsNoGoodsKind() {
        XCTAssertFalse(MarketplaceBridge.shownKinds.contains(.goods))
        XCTAssertTrue(MarketplaceBridge.shownKinds.contains(.equipmentOrVehicle))
    }
}

final class MarketLandingTests: XCTestCase {
    func testOneListingOpensItsPage() {
        XCTAssertEqual(MarketLanding.decide(matchingListingIDs: ["42"]), .listing("42"))
    }

    func testSeveralOrNoneFilterTheList() {
        XCTAssertEqual(MarketLanding.decide(matchingListingIDs: ["1", "2"]), .filtered)
        XCTAssertEqual(MarketLanding.decide(matchingListingIDs: []), .filtered)
    }

    func testFocusMatchesExactEquipmentOnly() {
        let focus = MarketEquipmentFocus(equipmentID: "oven", tradeID: "bakery", vehicleModels: [], name: "Oven")
        XCTAssertTrue(focus.matches(family: "oven", listingTradeID: "bakery"))
        XCTAssertFalse(focus.matches(family: "mixer", listingTradeID: "bakery"))
        XCTAssertFalse(focus.matches(family: "oven", listingTradeID: "cafe"))
    }

    func testFocusMatchesVehicleModels() {
        let focus = MarketEquipmentFocus(equipmentID: "van", tradeID: "bakery", vehicleModels: ["van_a", "van_b"], name: "Van")
        XCTAssertTrue(focus.matches(family: "van_b", listingTradeID: ""))
        XCTAssertFalse(focus.matches(family: "truck", listingTradeID: ""))
    }
}
