import XCTest
import GameCore
import Finance
import Businesses
import Events
import OnlineLogic
import Simulation

final class CheatVenturePayoutTests: XCTestCase {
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

    private let friend = (id: "0b4c7a52-1111-4222-8333-444455556666", name: "Ingrid Solheim")
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func partnered(seed: Int) throws -> (engine: GameEngine, id: Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 300_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("could not start a company") }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        let price = e.jvFairPrice(companyID: id, pct: 20)
        XCTAssertNil(e.jvRemoteJoin(companyID: id, playerID: friend.id, name: friend.name, pct: 20, price: price))
        e.jvSetRemote(companyID: id, ventureID: "venture-1")
        return (e, id)
    }

    func testABuyBackTheServerChargedIsPaidOnce() throws {
        var (e, id) = try partnered(seed: 901)
        var wallet = Wallet((e.state.cash * 100).rounded() / 100)
        let start = wallet.balance
        let price = 50_000.0
        wallet.balance -= price
        XCTAssertNil(e.jvPartnerLeft(companyID: id, memberID: "p:" + friend.id, price: price))
        try wallet.sync(&e)
        try wallet.sync(&e)
        let paid = start - wallet.balance
        XCTAssertEqual(paid, price, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, wallet.balance, accuracy: 0.05)
        XCTAssertEqual(e.jvStakes(companyID: id).count, 1)
    }

    func testAVotedDividendTheServerChargedIsPaidOnce() throws {
        var (e, id) = try partnered(seed: 902)
        e.update { s, _, _ in Ledger.moveRaw(&s, 4_000_000, businessID: id); if let i = s.companyIndex(id) { s.companies[i].shareCapital = 0; s.companies[i].activityHistory = [ActivityMonth(monthIndex: 0, revenue: 2_000_000, profit: 600_000)] } }
        var wallet = Wallet((e.state.cash * 100).rounded() / 100)
        let start = wallet.balance
        let item = try XCTUnwrap(e.jvMakeItem(companyID: id, kind: .dividend, amount: 10_000).item)
        guard case .called(let mid) = e.jvCallUrgent(companyID: id, reason: "Dividend", items: [item], now: t0) else { return XCTFail("not called") }
        e.jvLinkItem(companyID: id, meetingID: mid, itemID: item.id, remoteID: "item-1", remoteMeeting: "meeting-1", closesAt: t0.timeIntervalSince1970 + 3600)
        wallet.balance -= 2_000
        XCTAssertTrue(e.jvRemoteResult(companyID: id, meetingID: mid, itemID: item.id, passed: true))
        try wallet.sync(&e)
        try wallet.sync(&e)
        XCTAssertEqual(start - wallet.balance, 2_000, accuracy: 1)
        XCTAssertEqual(e.state.cash, start - 2_000, accuracy: 1)
    }
}
