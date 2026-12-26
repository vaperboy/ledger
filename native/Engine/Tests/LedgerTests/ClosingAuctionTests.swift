import XCTest
import GameCore
import Finance
import Businesses
import SaveSystem
import Simulation

final class ClosingAuctionTests: XCTestCase {
    private let start = 1_000_000.0
    private let over = 1_000_000.0 + 3 * 86_400

    private func game() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        e.update { s, _, _ in Ledger.move(&s, 40_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        for _ in 0..<(7 * 4) { e.nextDay() }
        return (e, id)
    }

    func testClosingPutsMachinesAndStockOnSaleAndPaysNothingAtOnce() throws {
        var (e, id) = try game()
        let machines = e.state.holdings.used(by: id, kind: .equipment)
        let inventory = try XCTUnwrap(e.state.company(id)).inventory
        let cash = e.state.cash
        XCTAssertTrue(e.windUpCompany(companyID: id, now: start))
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.5)
        let auction = try XCTUnwrap(e.closingAuction(companyID: id))
        XCTAssertEqual(auction.endsAt, over)
        XCTAssertEqual(auction.lots.filter { $0.kind == .machine }.count, machines.count)
        XCTAssertFalse(machines.isEmpty)
        let stock = auction.lots.filter { $0.kind == .stock || $0.kind == .goods }.reduce(0) { $0 + $1.value }
        XCTAssertEqual(stock, inventory, accuracy: 1)
        XCTAssertTrue(e.state.holdings.used(by: id, kind: .equipment).isEmpty)
    }

    func testTheCityBuysWhatNobodyBoughtForAFifthOnlyWhenThreeRealDaysArePast() throws {
        var (e, id) = try game()
        let terms = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertTrue(e.windUpCompany(companyID: id, now: start))
        let auction = try XCTUnwrap(e.closingAuction(companyID: id))
        let value = auction.lots.reduce(0) { $0 + $1.value }
        XCTAssertEqual(auction.cityOffer, value * 0.2, accuracy: Double(auction.lots.count))
        for _ in 0..<60 { e.nextDay() }
        e.settleClosingAuctions(now: over - 1)
        XCTAssertFalse(try XCTUnwrap(e.closingAuction(companyID: id)).settled)
        let before = e.state.cash
        e.settleClosingAuctions(now: over)
        XCTAssertEqual(e.state.cash - before, terms.toOwner - terms.fromAccount, accuracy: 1)
        XCTAssertTrue(try XCTUnwrap(e.closingAuction(companyID: id)).settled)
        let after = e.state.cash
        e.settleClosingAuctions(now: over + 1_000)
        XCTAssertEqual(e.state.cash, after, "settled once")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testDebtsArePaidFirstAndTheRestComesFromTheAccount() throws {
        var (e, id) = try game()
        e.update { s, _, _ in s.bills.add("other", by: id, 10_000_000) }
        let terms = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertTrue(e.windUpCompany(companyID: id, now: start))
        let auction = try XCTUnwrap(e.closingAuction(companyID: id))
        XCTAssertEqual(auction.debtLeft, terms.debts, accuracy: 1)
        XCTAssertGreaterThan(terms.fromAccount, 0)
        XCTAssertEqual(terms.toOwner, 0)
        let cash = e.state.cash
        e.settleClosingAuctions(now: over)
        let done = try XCTUnwrap(e.closingAuction(companyID: id))
        XCTAssertEqual(cash - e.state.cash, terms.fromAccount, accuracy: 1)
        XCTAssertEqual(done.paidToOwner, 0, accuracy: 1)
        XCTAssertEqual(e.state.company(id)?.end?.bill?.things ?? -1, done.raised, accuracy: 1)
    }

    func testAPlayerBuyingALotPaysTheDebtsFirstAndTheCityDoesNotBuyItAgain() throws {
        var (e, id) = try game()
        XCTAssertTrue(e.windUpCompany(companyID: id, now: start))
        let lot = try XCTUnwrap(e.closingAuction(companyID: id)?.lots.first { $0.kind == .machine })
        e.noteClosingListing(companyID: id, lotID: lot.id, serverID: "L1")
        let cash = e.state.cash
        let sale = OnlineSettlement(id: "s1", amount: 700, currency: "GBP", kind: "pm_sale", label: "Sold.",
                                    meta: .object(["kind": .string("equipmentOrVehicle"), "listingID": .string("L1"), "quantity": .number(1)]))
        e.bookOnlineSettlements([sale])
        let auction = try XCTUnwrap(e.closingAuction(companyID: id))
        let sold = try XCTUnwrap(auction.lots.first { $0.id == lot.id })
        XCTAssertEqual(sold.left, 0)
        XCTAssertEqual(sold.cityPrice, 0)
        XCTAssertEqual(auction.raised, e.state.cash - cash + min(700, auction.debts), accuracy: 1)
        e.bookOnlineSettlements([sale])
        XCTAssertEqual(try XCTUnwrap(e.closingAuction(companyID: id)).raised, auction.raised, "the same sale is booked once")
    }

    func testASaleSurvivesSavingAndAnOldSaveWithoutOneHasNone() throws {
        var (e, id) = try game()
        XCTAssertTrue(e.closingAuctions().isEmpty)
        XCTAssertTrue(e.windUpCompany(companyID: id, now: start))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-closing-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try SaveStore(directory: dir)
        try store.save(e.state, summary: store.summary(of: e.state, trades: e.data.catalog))
        let loaded = try store.load()
        XCTAssertEqual(loaded, e.state)
        let (data, events, marketing) = try GameEngine.loadResources()
        let copy = GameEngine(state: loaded, data: data, events: events, marketing: marketing)
        XCTAssertEqual(copy.closingAuctions(), e.closingAuctions())
    }
}
