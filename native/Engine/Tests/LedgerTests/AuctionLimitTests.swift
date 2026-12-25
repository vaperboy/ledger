import XCTest
import Simulation

final class AuctionLimitTests: XCTestCase {
    private func book(endsAt: Double = 3_600) -> (AuctionBook, String) {
        var b = AuctionBook(me: "me")
        b.addOther(item: ArtifactItem(defID: ArtifactCatalog.defs[0].id, serial: 1), seller: "seller", startPrice: 100, reserve: nil, duration: .oneHour, startsAt: 0, endsAt: endsAt)
        return (b, b.auctions[0].id)
    }

    func testSettingALimitPlacesTheSmallestBidAndKeepsTheLimit() throws {
        var (b, id) = book()
        XCTAssertTrue(try b.setLimit(id, limit: 500, now: 10, cash: 1_000))
        XCTAssertEqual(b.auctions[0].currentPrice, 100)
        XCTAssertEqual(b.auctions[0].limit, 500)
    }

    func testBeingOutbidIsAnsweredInTheSmallestStepUpToTheLimit() throws {
        var (b, id) = book()
        try b.setLimit(id, limit: 500, now: 10, cash: 1_000)
        try b.place(id, bidder: "other", amount: 200, now: 20)
        XCTAssertEqual(b.auctions[0].leader, "me")
        XCTAssertEqual(b.auctions[0].currentPrice, 200 + AuctionRules.increment(at: 200))
        try b.place(id, bidder: "other", amount: 500, now: 30)
        XCTAssertEqual(b.auctions[0].leader, "other")
    }

    func testRaisingTheLimitWhileLeadingPlacesNoBid() throws {
        var (b, id) = book()
        try b.setLimit(id, limit: 300, now: 10, cash: 1_000)
        XCTAssertFalse(try b.setLimit(id, limit: 400, now: 11, cash: 1_000))
        XCTAssertEqual(b.auctions[0].bids.count, 1)
        XCTAssertEqual(b.auctions[0].limit, 400)
    }

    func testALimitAboveTheFreeCashIsRefused() {
        var (b, id) = book()
        XCTAssertThrowsError(try b.setLimit(id, limit: 2_000, now: 10, cash: 1_000))
        XCTAssertTrue(b.auctions[0].bids.isEmpty)
    }

    func testBiddersAreCountedOnce() throws {
        var (b, id) = book()
        try b.place(id, bidder: "a", amount: 100, now: 1)
        try b.place(id, bidder: "b", amount: 200, now: 2)
        try b.place(id, bidder: "a", amount: 300, now: 3)
        XCTAssertEqual(b.auctions[0].bidderCount, 2)
    }
}
