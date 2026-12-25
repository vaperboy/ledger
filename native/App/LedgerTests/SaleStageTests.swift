import XCTest
@testable import Ledger

final class SaleStageTests: XCTestCase {
    private func state(method: String = "offers", status: String = "open", selling: Bool = false, bid: Double? = nil, leading: Bool = false,
                       below: Bool? = nil, seconds: Double? = nil, rest: Double? = nil, mine: HomeSaleOffer.Mine? = nil, offers: [HomeSaleOffer] = []) -> HomeSaleState {
        HomeSaleState(listingID: "a", title: "Sjogata 12", method: method, status: status, selling: selling, asking: 640, custom: "round", low: 500, high: 800,
                      bid: bid, leading: leading, myMax: nil, nextBid: nil, belowReserve: below, secondsLeft: seconds, paySecondsLeft: nil, restToPay: rest, mine: mine, offers: offers)
    }

    func testABuyerSeesWhereTheSaleStands() {
        XCTAssertEqual(SaleStage.of(state()), .forSale)
        XCTAssertEqual(SaleStage.of(state(mine: HomeSaleOffer.Mine(id: "1", amount: 600, counter: nil, status: "open"))), .youOffered(600))
        XCTAssertEqual(SaleStage.of(state(mine: HomeSaleOffer.Mine(id: "1", amount: 600, counter: 620, status: "countered"))), .priceBack(offered: 600, wanted: 620))
        XCTAssertEqual(SaleStage.of(state(method: "round", bid: 590, leading: true, seconds: 100)), .winning(590))
        XCTAssertEqual(SaleStage.of(state(method: "round", bid: 590, leading: true, below: true, seconds: 0)), .waitingForSeller(590))
        XCTAssertEqual(SaleStage.of(state(method: "auction", seconds: 100)), .noBids)
        XCTAssertEqual(SaleStage.of(state(status: "agreed", rest: 90)), .payRest(90))
    }

    func testASellerSeesWhereTheSaleStands() {
        XCTAssertEqual(SaleStage.of(state(selling: true)), .noOffers)
        let offer = HomeSaleOffer(id: "1", name: "Jun", amount: 600, counter: nil, status: "open")
        XCTAssertEqual(SaleStage.of(state(selling: true, offers: [offer])), .offerIn(name: "Jun", amount: 600))
        XCTAssertEqual(SaleStage.of(state(method: "round", selling: true, bid: 610, below: true, seconds: 0)), .takeTheBid(610))
        XCTAssertEqual(SaleStage.of(state(method: "round", selling: true, bid: 660, seconds: 100)).headline(asking: 640) { "\(Int($0))" }, "More than you asked")
        XCTAssertEqual(SaleStage.of(state(status: "sold", selling: true, bid: 600)), .sold(600))
    }

    func testASaleCannotBeTakenOffOnceABidReachesThePrice() {
        XCTAssertTrue(SaleStage.canWithdraw(state(selling: true, bid: 600)))
        XCTAssertFalse(SaleStage.canWithdraw(state(method: "round", selling: true, bid: 640)))
        XCTAssertFalse(SaleStage.canWithdraw(state()))
    }
}
