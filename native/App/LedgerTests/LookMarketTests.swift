import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class LookMarketTests: XCTestCase {
    private func listing(_ id: String, look: String = "outfit.navypin", method: String = "price", status: String = "live", mine: Bool = false, price: Int = 50, leading: Bool = false,
                         won: Bool = false, bidIn: Bool = false, created: Double = 0, ends: Double = 1_000) -> LookListing {
        LookListing(id: id, look: look, method: method, status: status, mine: mine, seller: "s", price: price, start: price, minimum: nil, maximum: nil, leading: leading, won: won, bidIn: bidIn,
                    bids: bidIn ? 1 : 0, ladder: [], fee: 0, createdAt: created, endsAt: ends)
    }

    func testTheServerAnswerIsRead() throws {
        let text = """
        {"listing":"a","now":10,"me":"m","listings":[{"id":"a","look":"outfit.aviator","method":"auction","status":"live","mine":false,"seller":"s","price":45,"start":40,"minimum":48,"maximum":120,
        "leading":true,"won":false,"bidIn":true,"bids":2,"ladder":[{"bidder":"m","amount":45,"at":9.5}],"fee":0,"createdAt":1.5,"endsAt":99}],"names":{"s":"Sela"},
        "own":[{"look":"hair.afro","since":5.25,"from":"store","state":"free","until":null}],"freeGold":12,"feePercent":5.00,"days":14,"holdDays":7,"state":{}}
        """
        let read = try JSONDecoder().decode(LookMarketRead.self, from: Data(text.utf8))
        XCTAssertEqual(read.listings.first?.minimum, 48)
        XCTAssertEqual(read.own.first?.state, "free")
        XCTAssertEqual(read.names["s"], "Sela")
        let price = try JSONDecoder().decode(LookPriceRead.self, from: Data(#"{"look":"outfit.aviator","price":60,"estimated":true,"sales":0,"days":30,"low":null,"high":null,"trend":null,"floor":30,"ceiling":120,"feePercent":5.00}"#.utf8))
        XCTAssertTrue(price.estimated)
        XCTAssertNil(price.low)
    }

    func testBrowsingShowsOnlyLiveLooksOfTheChosenKind() {
        let all: [LookListing] = [listing("a", price: 70, created: 1), listing("b", look: "hair.afro", price: 40, created: 3), listing("c", status: "sold"), listing("d", ends: 5),
                                  listing("e", look: "gold.flair.bull", price: 55, created: 2), listing("f", look: "no.such.look")]
        XCTAssertEqual(LookMarketFilter().apply(all, now: 10).map(\.id), ["b", "e", "a"])
        XCTAssertEqual(LookMarketFilter(sort: .low).apply(all, now: 10).map(\.id), ["b", "e", "a"])
        XCTAssertEqual(LookMarketFilter(sort: .high).apply(all, now: 10).map(\.id), ["a", "e", "b"])
        XCTAssertEqual(LookMarketFilter(kind: .hair).apply(all, now: 10).map(\.id), ["b"])
        XCTAssertEqual(LookMarketFilter(query: " HAIR ").apply(all, now: 10).map(\.id), ["b"])
    }

    func testEachListingStateHasItsWord() {
        XCTAssertEqual(LookMineSection.standing(listing("a", mine: true)).text, "For sale")
        XCTAssertEqual(LookMineSection.standing(listing("a", method: "auction", leading: true)).text, "You lead")
        XCTAssertEqual(LookMineSection.standing(listing("a", method: "auction", bidIn: true)).text, "Outbid")
        XCTAssertEqual(LookMineSection.standing(listing("a", status: "sold", mine: true)).text, "Sold")
        XCTAssertEqual(LookMineSection.standing(listing("a", status: "sold", won: true)).text, "Yours")
        XCTAssertEqual(LookMineSection.standing(listing("a", status: "sold", bidIn: true)).text, "Lost")
        XCTAssertEqual(LookMineSection.standing(listing("a", status: "unsold", mine: true)).text, "Not sold")
        XCTAssertEqual(LookMineSection.standing(listing("a", status: "cancelled", mine: true)).text, "Taken back")
        XCTAssertEqual(LookMineSection.rows([listing("a"), listing("b", mine: true), listing("c", method: "auction", bidIn: true)], auctionsOnly: false).map(\.id), ["b", "c"])
        XCTAssertEqual(LookMineSection.rows([listing("b", mine: true), listing("c", method: "auction", bidIn: true)], auctionsOnly: true).map(\.id), ["c"])
    }

    func testEveryRefusalOfTheServerHasPlainWords() {
        for key in ["look_gone", "look_listed", "look_held", "look_gold_new", "look_price", "look_pair", "look_account_new", "look_admin", "price_changed", "auction_bound", "auction_limit", "auction_level"] {
            XCTAssertNotNil(LookMarketWords.problems[key], key)
        }
    }

    func testASoldOutfitAndHairComeOffThePlayer() {
        let worn = AvatarLook(hair: "afro", outfit: "aviator")
        XCTAssertEqual(LookShelf.undressed(worn, without: ["outfit.aviator"]).outfit, AvatarParts.defaultOutfit)
        XCTAssertEqual(LookShelf.undressed(worn, without: ["outfit.aviator"]).hair, "afro")
        XCTAssertEqual(LookShelf.undressed(worn, without: ["hair.afro"]).hair, "short")
        XCTAssertEqual(LookShelf.undressed(worn, without: []), worn)
    }

    func testTheWaitIsSaidBeforeSelling() {
        XCTAssertNil(LookMarketWords.block(LookOwned(look: "hair.afro", since: 0, from: "store", state: "free", until: nil)))
        XCTAssertNotNil(LookMarketWords.block(LookOwned(look: "hair.afro", since: 0, from: "store", state: "held", until: 90_000)))
        XCTAssertNotNil(LookMarketWords.block(LookOwned(look: "hair.afro", since: 0, from: "pass", state: "bound", until: nil)))
        XCTAssertEqual(LookMarketWords.trend(-6), "Down 6% this week")
        XCTAssertNil(LookMarketWords.trend(nil))
    }

    func testTheCardFitsTheNarrowestPhone() {
        let width: CGFloat = (320 - 2 * MB.Space.page - MB.Space.m) / 2
        for look in ["outfit.aviator", "card.burgundy", "gold.flair.bull"] {
            let card = LookListingCard(listing: listing("a", look: look, method: "auction"), seller: "A player with a long name")
            XCTAssertLessThanOrEqual(UIHostingController(rootView: card).sizeThatFits(in: CGSize(width: width, height: 10_000)).width, width + 0.5, look)
        }
    }

    func testTheSellRequestOpensTheMarketplace() {
        XCTAssertEqual(PhoneTab.requested(by: .marketLook("hair.afro")), .buy)
        XCTAssertEqual(MarketplaceRoute.look(.sell("hair.afro")).title, "Sell a look")
    }
}
