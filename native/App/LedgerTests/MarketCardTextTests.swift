import XCTest
import Countries
import PlayerMarket
@testable import Ledger

final class MarketCardTextTests: XCTestCase {
    private var styleBefore: NumberStyle = .english

    override func setUp() {
        super.setUp()
        styleBefore = NumberStyle.home
        NumberStyle.home = .english
    }

    override func tearDown() {
        NumberStyle.home = styleBefore
        super.tearDown()
    }

    private func item(amount: Double = 100, usual: Double = 0, mine: Bool = false, chip: String = "In stock", online: Bool? = nil, kind: ListingKind? = .equipmentOrVehicle) -> MarketItem {
        MarketItem(id: "e1", source: .engine(1), category: .machines, kind: "equipment", title: "Oven", seller: "Mira H.", amount: amount, stock: 1,
                   inStock: false, chip: chip, mine: mine, online: online, daysListed: 0, daysLeft: 10, photo: nil, groupIDs: [1], listingKind: kind, usual: usual)
    }

    func testSellerLineNamesTheSellerAndTheFact() {
        XCTAssertEqual(item().subline, "Mira H., in stock")
        XCTAssertEqual(item(chip: "Good", online: true).subline, "Mira H., good, online")
        XCTAssertEqual(item(mine: true).subline, "You, in stock")
        XCTAssertEqual(item(chip: TradeWords.age(0)).subline, "Mira H., new")
    }

    func testTagSaysWhoseListingThenShareThenCheapness() {
        XCTAssertEqual(item(amount: 50, usual: 100, mine: true).tag, "Your listing")
        XCTAssertEqual(item(kind: .businessShare).tag, "Share")
        XCTAssertEqual(item(amount: 88, usual: 100).tag, "12% below usual")
        XCTAssertNil(item(amount: 97, usual: 100).tag)
        XCTAssertNil(item(amount: 120, usual: 100).tag)
        XCTAssertNil(item(amount: 80).tag)
    }

    func testStandingAgainstTheUsualPrice() {
        XCTAssertEqual(MarketBrowse.standing(price: 100, usual: 100), "Fair")
        XCTAssertEqual(MarketBrowse.standing(price: 120, usual: 100), "High")
        XCTAssertEqual(MarketBrowse.standing(price: 80, usual: 100), "Low")
        XCTAssertEqual(MarketBrowse.standing(price: 80, usual: 0), "Seller's price")
    }
}
