import XCTest
import GameCore
import OnlineLogic
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class ServerWalletOnceTests: XCTestCase {
    private func shop(seed: Int, country: String) throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: seed, country: country)
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000) }
        }
        return (e, id)
    }

    private func purchase(currency: String, price: Double) -> OnlineSettlement {
        OnlineSettlement(id: "buy-1", amount: 0, currency: currency, kind: "company_stake_purchase", label: "Bought",
                         meta: .object(["offerID": .string("o-9"), "price": .number(price), "transferTax": .number(price * 0.02), "share": .number(0.2), "name": .string("Cy's Cafe"),
                                        "seller": .string("Cy")]),
                         accountAmount: -price * 1.02)
    }

    func testABusinessPurchaseTheServerAlreadyTookIsNotReportedAsSpentAgain() throws {
        var e = try MoneyLoop.rich(seed: 31, country: "NO")
        let before = try XCTUnwrap(e.accountSnapshot()).cash
        XCTAssertEqual(e.bookOnlineSettlements([purchase(currency: "NOK", price: 5_000)]).count, 1)
        XCTAssertEqual(before - (e.state.cash * 100).rounded() / 100, 5_100, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).cash, before, accuracy: 0.01)
    }

    func testAListedBusinessCostsAnotherPlayerOfTheSameCountryTheAskingPrice() throws {
        var (seller, id) = try shop(seed: 21, country: "UK")
        let reference = try XCTUnwrap(seller.businessMarketPrice(companyID: id))
        _ = try XCTUnwrap(seller.listBusinessForSale(companyID: id, price: reference).listingID)
        let offer = try XCTUnwrap(seller.businessListingsToPublish().first)
        XCTAssertEqual(offer.currency, "GBP")
        let buyer = try MoneyLoop.rich(seed: 22, country: "UK")
        let row = ServerBusinessListing(id: "L1", sellerName: "Bo", name: offer.name, tradeID: offer.tradeID, countryCode: offer.countryCode, currency: offer.currency,
                                        value: offer.ask, ask: offer.ask, share: 1, daysLeft: 9, snapshot: offer.snapshot)
        XCTAssertEqual(buyer.homePrice(of: row), offer.ask, accuracy: 0.01)
    }

    private struct Wallet {
        var balance: Double
        var base: Double

        init(_ cash: Double) { balance = cash; base = cash }

        mutating func sync(_ e: inout GameEngine) throws {
            let snapshot = try XCTUnwrap(e.accountSnapshot())
            balance += snapshot.cash - base
            base = balance
            e.adoptServerCash(snapshot.cashCorrection(serverCash: balance), settling: snapshot.walletBooked)
        }
    }

    private struct NumberedWallet {
        var balance: Double
        var base: Double
        var claim = 0.0
        var sync = 0

        init(_ cash: Double) { balance = cash; base = cash }

        mutating func receive(_ snapshot: AccountSnapshot) -> (cash: Double, sync: Int) {
            let from = sync > 0 && snapshot.ack != sync ? claim : base
            balance += snapshot.cash - from
            base = balance
            claim = snapshot.cash
            sync += 1
            return (balance, sync)
        }

        static func take(_ answer: (cash: Double, sync: Int), for snapshot: AccountSnapshot, into e: inout GameEngine) {
            e.adoptServerCash(snapshot.cashCorrection(serverCash: answer.cash), settling: snapshot.walletBooked, sync: answer.sync)
        }
    }

    func testMoneyTheServerPaidSurvivesALostAnswer() throws {
        var e = try MoneyLoop.rich(seed: 41, country: "NO")
        let start = try XCTUnwrap(e.accountSnapshot()).cash
        var server = NumberedWallet(start)
        let first = try XCTUnwrap(e.accountSnapshot())
        NumberedWallet.take(server.receive(first), for: first, into: &e)
        server.balance += 7_000
        _ = server.receive(try XCTUnwrap(e.accountSnapshot()))
        e.update { s, _, _ in s.cash += 500 }
        let again = try XCTUnwrap(e.accountSnapshot())
        NumberedWallet.take(server.receive(again), for: again, into: &e)
        XCTAssertEqual(server.balance, start + 7_500, accuracy: 0.01)
        XCTAssertEqual(e.state.cash, start + 7_500, accuracy: 0.01)
    }

    func testTheAnswerTheGameTookIsNamedInTheNextReportAndSavedWithTheCash() throws {
        var e = try MoneyLoop.rich(seed: 42, country: "NO")
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).ack, 0)
        e.adoptServerCash(0, settling: 0, sync: 12)
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).ack, 12)
        XCTAssertEqual(AccountSyncWire.account(try XCTUnwrap(e.accountSnapshot()))["ack"], .number(12))
        let kept = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(OnlineSettlements.acknowledgedSync(kept), 12)
    }

    func testAReportMeasuredBeforeACorrectionIsNotSentAfterIt() {
        var state = AccountSyncState()
        let first = AccountSnapshot(currency: "NOK", cash: 100, netWorth: 100, gameWeek: 3)
        let waiting = AccountSnapshot(currency: "NOK", cash: 110, netWorth: 110, gameWeek: 4)
        state.offer(first)
        state.offer(waiting)
        state.settle(.accepted, sent: first, now: 1, random: 1)
        XCTAssertNotNil(state.pending)
        state.discardPending()
        XCTAssertNil(state.pending)
    }

    private func cents(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    private func settlement(_ e: GameEngine, _ id: Int, price: Double, currency: String, account: Double) -> OnlineSettlement {
        OnlineSettlement(id: "sale-1", amount: 0, currency: currency, kind: "company_stake_sale", label: "Sold",
                         meta: .object(["offerID": .string("o-1"), "listingKey": .string(GameEngine.companyKey(seed: e.state.seed, companyID: id)), "buyer": .string("Ann"), "name": .string("Cafe"),
                                        "share": .number(0.2), "price": .number(price), "fee": .number(price * 0.03), "received": .number(price * 0.97), "transferTax": .number(price * 0.02)]),
                         accountAmount: account)
    }

    func testABusinessPurchaseLeavesTheWalletAndTheGameChargedOnce() throws {
        for country in ["NO", "UK"] {
            var e = try MoneyLoop.rich(seed: 41, country: country)
            var wallet = Wallet(cents(e.state.cash))
            let start = wallet.balance
            wallet.balance -= 5_100
            XCTAssertEqual(e.bookOnlineSettlements([purchase(currency: country == "UK" ? "GBP" : "NOK", price: 5_000)]).count, 1)
            try wallet.sync(&e)
            try wallet.sync(&e)
            XCTAssertEqual(wallet.balance, start - 5_100, accuracy: 0.05, country)
            XCTAssertEqual(e.state.cash, start - 5_100, accuracy: 0.05, country)
        }
    }

    func testAnAccountSyncBetweenTheServersChargeAndTheGamesBookingStillChargesOnce() throws {
        var e = try MoneyLoop.rich(seed: 42, country: "NO")
        var wallet = Wallet(cents(e.state.cash))
        let start = wallet.balance
        wallet.balance -= 5_100
        try wallet.sync(&e)
        XCTAssertEqual(e.bookOnlineSettlements([purchase(currency: "NOK", price: 5_000)]).count, 1)
        try wallet.sync(&e)
        XCTAssertEqual(wallet.balance, start - 5_100, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, start - 5_100, accuracy: 0.05)
    }

    func testASaleTheServerAlreadyPaidPaysTheSellerOnce() throws {
        var (e, id) = try shop(seed: 43, country: "UK")
        var wallet = Wallet(cents(e.state.cash))
        let start = wallet.balance
        wallet.balance += 9_700
        XCTAssertEqual(e.bookOnlineSettlements([settlement(e, id, price: 10_000, currency: "GBP", account: 9_700)]).count, 1)
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).cash, start, accuracy: 0.05)
        try wallet.sync(&e)
        try wallet.sync(&e)
        XCTAssertEqual(wallet.balance, start + 9_700, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, start + 9_700, accuracy: 0.05)
    }

    func testASaleRowTheServerNeverAppliedIsStillReportedAsEarned() throws {
        var (e, id) = try shop(seed: 44, country: "NO")
        let start = cents(e.state.cash)
        _ = e.bookOnlineSettlements([settlement(e, id, price: 10_000, currency: "NOK", account: 0)])
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).cash, start + 9_700, accuracy: 0.05)
    }

    func testMoneyHeldForABidOrADealIsStillInTheWallet() throws {
        var e = try MoneyLoop.rich(seed: 45, country: "NO")
        var wallet = Wallet(cents(e.state.cash))
        let start = wallet.balance
        e.syncAuctionHold(40_000)
        XCTAssertNil(e.holdForDeal(dealID: "d-1", amount: 7_000, label: "Marketplace").reason)
        try wallet.sync(&e)
        XCTAssertEqual(wallet.balance, start, accuracy: 0.05)
        wallet.balance -= 40_000
        e.syncAuctionHold(0)
        e.releaseDealHold(dealID: "d-1")
        try wallet.sync(&e)
        XCTAssertEqual(wallet.balance, start - 40_000, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, start - 40_000, accuracy: 0.05)
    }
}
