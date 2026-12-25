import XCTest
import GameCore
import OnlineLogic
@testable import Businesses
@testable import Simulation

final class CheatMarketBuyerPaysTests: XCTestCase {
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

    private let price = 7_000.0

    private func rows() -> [OnlineSettlement] {
        let meta: JSONValue = .object(["amount": .number(price), "dealID": .string("d-1")])
        return [OnlineSettlement(id: "h-1", amount: 0, currency: "NOK", kind: "property_hold", label: "Marketplace", meta: meta, accountAmount: -price),
                OnlineSettlement(id: "r-1", amount: 0, currency: "NOK", kind: "property_release", label: "Marketplace", meta: meta)]
    }

    private func deliver(_ e: inout GameEngine) {
        let item: JSONValue = .object(["id": .string("i-1"), "kind": .string("car"), "title": .string("Old car"), "base": .number(price)])
        let bought = OnlineSettlement(id: "b-1", amount: 0, currency: "NOK", kind: "market_purchase", label: "Bought",
                                      meta: .object(["dealID": .string("d-1"), "price": .number(price), "item": item]))
        XCTAssertEqual(e.bookOnlineSettlements([bought] + rows()).count, 3)
    }

    func testADealTheServerChargedIsPaidOnce() throws {
        var e = try MoneyLoop.rich(seed: 61, country: "NO")
        var wallet = Wallet((e.state.cash * 100).rounded() / 100)
        let start = wallet.balance
        XCTAssertNil(e.holdForDeal(dealID: "d-1", amount: price, label: "Marketplace").reason)
        try wallet.sync(&e)
        wallet.balance -= price
        deliver(&e)
        try wallet.sync(&e)
        try wallet.sync(&e)
        XCTAssertEqual(wallet.balance, start - price, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, start - price, accuracy: 0.05)
    }

    func testAnAccountSyncBeforeTheGameBooksTheDealStillChargesOnce() throws {
        var e = try MoneyLoop.rich(seed: 62, country: "NO")
        var wallet = Wallet((e.state.cash * 100).rounded() / 100)
        let start = wallet.balance
        XCTAssertNil(e.holdForDeal(dealID: "d-1", amount: price, label: "Marketplace").reason)
        wallet.balance -= price
        try wallet.sync(&e)
        deliver(&e)
        try wallet.sync(&e)
        try wallet.sync(&e)
        XCTAssertEqual(wallet.balance, start - price, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, start - price, accuracy: 0.05)
    }
}
