import XCTest
import OnlineLogic
import Simulation
@testable import Ledger

final class SupabaseAuctionsTests: XCTestCase {
    private let me = "508885c9-fed5-46cb-840d-b50fd91255a6"
    private let other = "c875a7eb-6aa9-4cca-9ce3-81658ae0f1b8"

    /// An answer as the server writes it: prices in game money, times as epoch seconds with fractions.
    private var json: String {
        """
        {"me": "\(me)", "now": 1794696729.079577,
         "names": {"\(me)": "Sella Nord", "\(other)": "Bram Wells"},
         "settled": [{"auctionID": "d024ed70-e5d8-4736-bbdf-d280544739aa", "role": "seller", "status": "sold", "price": 1600, "fee": 160, "completed": [],
                      "defID": "abacus", "serial": 7, "seller": "\(me)", "winner": "\(other)"},
                     {"auctionID": "2fbcc167-3c8b-4dd8-83a6-727e0b501b83", "role": "winner", "status": "sold", "price": 20000, "fee": 2000, "completed": ["counting"],
                      "defID": "seal", "serial": 3, "seller": "\(other)", "winner": "\(me)"}],
         "auctions": [
          {"id": "d024ed70-e5d8-4736-bbdf-d280544739aa", "bids": [{"at": 1794696728.646423, "amount": 1500, "bidder": "\(other)"}],
           "defID": "abacus", "value": 2000, "buyNow": 4000, "endsAt": 1794700000.5, "seller": "\(me)", "serial": 7, "status": "live", "reserve": 3000,
           "soldFor": null, "startsAt": 1794696728.58, "extensions": 1, "hasReserve": true, "minimumBid": 1515, "reserveMet": false, "startPrice": 1500, "durationHours": 6},
          {"id": "d5359c75-29c3-48d6-8508-c0965dda8434", "bids": [{"at": 1794696728.75, "amount": 20000, "bidder": "\(me)"}],
           "defID": "strongbox", "value": 20000, "buyNow": null, "endsAt": 1794700000, "seller": "\(other)", "serial": 2, "status": "live", "reserve": null,
           "soldFor": null, "startsAt": 1794696728.75, "extensions": 0, "hasReserve": true, "minimumBid": 20200, "reserveMet": false, "startPrice": 20000, "durationHours": 1}]}
        """
    }

    private func house() throws -> ServerAuctionHouse {
        try SupabaseWire.makeDecoder().decode(ServerAuctionHouse.self, from: Data(json.utf8))
    }

    func testTheServerAnswerDecodes() throws {
        let h = try house()
        XCTAssertEqual(h.me, me)
        XCTAssertEqual(h.auctions.count, 2)
        XCTAssertEqual(h.auctions[0].reserve, 3000)
        XCTAssertNil(h.auctions[1].reserve)
        XCTAssertEqual(h.auctions[0].bids[0].amount, 1500)
        XCTAssertEqual(h.settled[1].completed, ["counting"])
    }

    func testPricesFollowThePriceLevelAndTheViewerIsMe() throws {
        let level = 0.5
        let list: [Auction] = AuctionWire.auctions(try house(), level: level)
        XCTAssertEqual(list[0].id, "d024ed70-e5d8-4736-bbdf-d280544739aa")
        XCTAssertEqual(list[0].seller, GoldVault.meID)
        XCTAssertEqual(list[0].startPrice, 750)
        XCTAssertEqual(list[0].reserve, 1500, "the seller sees the reserve")
        XCTAssertEqual(list[0].buyNow, 2000)
        XCTAssertEqual(list[0].bids.first?.bidder, other)
        XCTAssertEqual(list[0].extensions, 1)
        XCTAssertEqual(list[0].duration, .sixHours)
        XCTAssertEqual(list[0].item.id, "abacus#7")
        XCTAssertEqual(list[1].leader, GoldVault.meID)
        XCTAssertEqual(list[1].duration, .oneHour)
        XCTAssertFalse(list[1].reserveMet, "a hidden reserve that is not met still reads as not met")
    }

    func testAMetHiddenReserveReadsAsMet() throws {
        var h = try house()
        h.auctions[1].reserveMet = true
        XCTAssertTrue(AuctionWire.auctions(h, level: 1)[1].reserveMet)
    }

    func testResultsBecomeSettlementsWithoutCash() throws {
        let s: [AuctionSettlement] = AuctionWire.settlements(try house(), level: 1)
        XCTAssertEqual(s.count, 2)
        XCTAssertEqual(s[0].seller, GoldVault.meID)
        XCTAssertEqual(s[0].winner, other)
        XCTAssertEqual(s[0].fee, 160)
        XCTAssertEqual(s[0].cash, 0, "money comes through the server's settlements, not here")
        XCTAssertEqual(s[1].winner, GoldVault.meID)
        XCTAssertEqual(s[1].seller, other)
        XCTAssertEqual(s[1].status, .sold)
    }

    func testNamesUseYouForTheViewer() throws {
        let n: [String: String] = AuctionWire.names(try house())
        XCTAssertEqual(n[GoldVault.meID], "You")
        XCTAssertNil(n[me])
        XCTAssertEqual(n[other], "Bram Wells")
    }

    func testMoneyAndPiecesConvert() {
        XCTAssertEqual(AuctionWire.local(2000, 1 / 13.5443038), 148)
        XCTAssertEqual(AuctionWire.game(148, 1 / 13.5443038), 2005)
        XCTAssertEqual(AuctionWire.value(defID: "abacus"), 2000)
        XCTAssertEqual(AuctionWire.piece("card.p.olive#12")?.defID, "card.p.olive")
        XCTAssertEqual(AuctionWire.piece("card.p.olive#12")?.serial, 12)
        XCTAssertNil(AuctionWire.piece("abacus"))
    }

    func testAuctionRefusalsReadPlainly() {
        let body = Data(#"{"code":"P0001","message":"auction_cash"}"#.utf8)
        XCTAssertEqual(SupabaseWire.mapError(status: 400, body: body), .rejected(ConflictVoice.voice(serverKey: "auction_cash", amount: "", context: .none).text))
    }
}
