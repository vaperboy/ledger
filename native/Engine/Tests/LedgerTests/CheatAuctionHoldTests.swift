import XCTest
import GameCore
import OnlineLogic
@testable import Businesses
@testable import Simulation

final class CheatAuctionHoldTests: XCTestCase {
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

    private let price = 6_000.0

    private func row(_ id: String, _ kind: String, moved: Double) -> OnlineSettlement {
        let meta: JSONValue = .object(["amount": .number(price), "gameMoney": .number(moved), "auctionID": .string("a-1")])
        return OnlineSettlement(id: id, amount: 0, currency: "NOK", kind: kind, label: "Auction", meta: meta, accountAmount: moved)
    }

    func testAWonAuctionIsPaidOnceFromTheHeldMoney() throws {
        var e = try MoneyLoop.rich(seed: 63, country: "NO")
        var wallet = Wallet((e.state.cash * 100).rounded() / 100)
        let start = wallet.balance
        wallet.balance -= price
        XCTAssertEqual(e.bookOnlineSettlements([row("h-1", "property_hold", moved: -price)]).count, 1)
        XCTAssertEqual(e.state.cash, start - price, accuracy: 0.05)
        try wallet.sync(&e)
        XCTAssertEqual(e.state.cash, start - price, accuracy: 0.05)
        XCTAssertEqual(e.bookOnlineSettlements([row("r-1", "property_release", moved: price), row("w-1", "auction_win", moved: -price)]).count, 2)
        XCTAssertEqual(e.state.cash, start - price, accuracy: 0.05)
        try wallet.sync(&e)
        try wallet.sync(&e)
        XCTAssertEqual(wallet.balance, start - price, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, start - price, accuracy: 0.05)
    }
}
