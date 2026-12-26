import XCTest
@testable import Ledger

@MainActor
final class MarketTourFaultsTests: XCTestCase {
    private struct Listing {
        let name: String
        let daysListed: Int
        let number: Int
    }

    func testMyListingsPutsTheNewestOnTop() {
        let listings: [Listing] = [Listing(name: "old", daysListed: 9, number: 1), Listing(name: "earlier today", daysListed: 0, number: 2), Listing(name: "just listed", daysListed: 0, number: 3)]
        let shown: [Listing] = MarketMineOrder.newestFirst(listings, daysListed: { $0.daysListed }, number: { $0.number })
        XCTAssertEqual(shown.map { $0.name }, ["just listed", "earlier today", "old"])
        XCTAssertTrue(MarketMineOrder.isNew(daysListed: 0))
        XCTAssertFalse(MarketMineOrder.isNew(daysListed: 1))
    }

    func testDeliveriesCollapseIntoOneLineWithTheNumber() {
        XCTAssertEqual(MarketMineOrder.deliveriesTitle(12), "12 deliveries on the way")
        XCTAssertEqual(MarketMineOrder.deliveriesNext(count: 12, when: "on your next day"), "Next one on your next day")
        XCTAssertEqual(MarketMineOrder.deliveriesTitle(1), "1 delivery on the way")
    }

    func testEachListedCarAndVanModelShowsItsOwnKindOfPicture() {
        let pairs: [(String, String, String)] = [("car", "Nordhav 70 estate", "Vallon 30 hatchback"), ("van", "Fenwick Carrier panel van", "Halden Courier van")]
        for (kind, first, second) in pairs {
            let a: ArtSource? = MarketPhoto.player(kind: kind, family: kind.capitalized, ref: "", seed: "a", title: first)
            let b: ArtSource? = MarketPhoto.player(kind: kind, family: kind.capitalized, ref: "", seed: "a", title: second)
            XCTAssertNotNil(a, first)
            XCTAssertNotNil(b, second)
            XCTAssertNotEqual(a, b, first + " and " + second)
        }
    }

    func testAModelWithItsOwnPictureShowsIt() {
        XCTAssertEqual(MarketModelPictures.named("Lyra Estate"), "car_estate")
        XCTAssertEqual(MarketModelPictures.named("Moverra 20 Plus"), "van_box_var")
        XCTAssertEqual(MarketModelPictures.named("Moverra 20"), "van_box")
        XCTAssertNil(MarketModelPictures.named("Nordhav 70 estate"))
        XCTAssertEqual(MarketPhoto.engineEquipment(family: "car_s", isVehicle: true, seed: "1", title: "Lyra Estate"), ArtLibrary.cellSource(.items, "car_estate"))
    }

    func testABankPageHasOneWayBackNotTwo() {
        for tab in [BankTab.loans, .tax, .statements] {
            XCTAssertTrue(BankApp.backGoesToAccount(tab, linked: nil))
            XCTAssertFalse(BankApp.showsAccountChip(tab, linked: nil))
            XCTAssertTrue(BankApp.showsAccountChip(tab, linked: tab))
        }
        XCTAssertFalse(BankApp.showsAccountChip(.account, linked: nil))
    }
}
