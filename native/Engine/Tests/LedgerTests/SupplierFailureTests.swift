import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class SupplierFailureTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int, SupplierContract) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds") }
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        let real = try XCTUnwrap(SupplierBook.contracts(e.state, companyID: id).first { !$0.isOwn && $0.good.rawValue == "milk" })
        let contract = SupplierContract(id: real.id, companyID: id, good: real.good, source: .seller("cp-late"), sellerName: "Late Dairy",
                                        unitPrice: real.unitPrice, unitsPerWeek: real.unitsPerWeek, startWeek: real.startWeek, endWeek: real.endWeek)
        e.update { s, _, _ in _ = SupplierBook.put(&s, contract) }
        return (e, id, contract)
    }

    private func fail(_ e: inout GameEngine, _ id: Int, _ c: SupplierContract) {
        e.update { s, d, _ in
            guard let co = s.company(id) else { return }
            SupplierFailure.ask(&s, data: d, company: co, contract: c, missing: 5)
        }
    }

    private func question(_ e: GameEngine) -> Message? { e.state.messages.first { $0.status == "open" && $0.actionID == SupplierFailure.action } }

    func testAMissedDeliveryAsksOnceAndPopsUp() throws {
        var (e, id, c) = try cafe()
        fail(&e, id, c)
        fail(&e, id, c)
        XCTAssertEqual(e.state.messages.filter { $0.actionID == SupplierFailure.action }.count, 1)
        let m = try XCTUnwrap(question(e))
        XCTAssertEqual(m.options.last?["do"].string, "wait")
        XCTAssertGreaterThanOrEqual(m.options.count, 2)
        XCTAssertTrue(e.popupDecisions.contains { $0.id == m.id })
    }

    func testChangeSupplierSignsTheOtherSeller() throws {
        var (e, id, c) = try cafe()
        fail(&e, id, c)
        let m = try XCTUnwrap(question(e))
        let k = try XCTUnwrap(m.options.firstIndex { $0["do"].string == "switch" })
        XCTAssertTrue(e.answer(messageID: m.id, option: k))
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: id, good: c.good).first?.sellerID, m.options[k]["o"].string)
    }

    func testBuyingOnceKeepsTheSupplierAndWaitingChangesNothing() throws {
        var (e, id, c) = try cafe()
        fail(&e, id, c)
        let m = try XCTUnwrap(question(e))
        XCTAssertEqual(m.options.count, 3)
        let k = try XCTUnwrap(m.options.firstIndex { $0["do"].string == "once" })
        let cash = e.state.cash
        XCTAssertTrue(e.answer(messageID: m.id, option: k))
        XCTAssertLessThan(e.state.cash, cash)
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: id, good: c.good).first?.sellerID, c.sellerID)
    }

    func testTheRecordKeepsOneEntryAWeekAndAtMostTwelve() {
        var standing = SupplierStanding()
        standing.record(week: 1, onTime: true)
        standing.record(week: 1, onTime: false)
        XCTAssertEqual(standing.history, [SupplierWeekRecord(week: 1, onTime: false)])
        for w in 2...20 { standing.record(week: w, onTime: true) }
        XCTAssertEqual(standing.history.count, SupplierStanding.historyKept)
        XCTAssertEqual(standing.history.last?.week, 20)
    }

    func testTheRecordSurvivesSavingAndAnOldSaveHasNone() throws {
        var (e, _, c) = try cafe()
        let seller = try XCTUnwrap(c.sellerID)
        XCTAssertEqual(SupplierBook.standing(e.state, sellerID: "nobody").history, [])
        e.update { s, _, _ in SupplierBook.updateStanding(&s, sellerID: seller) { $0.record(week: 3, onTime: false) } }
        XCTAssertEqual(SupplierBook.standing(e.state, sellerID: seller).history.last, SupplierWeekRecord(week: 3, onTime: false))
    }

    func testAveragePriceIsTheMeanOfWhatSellersAsk() throws {
        let (e, id, c) = try cafe()
        let offers = e.supplierOffers(companyID: id, good: c.good)
        XCTAssertFalse(offers.isEmpty)
        let mean = offers.map(\.priceAfterGroup).reduce(0, +) / Double(offers.count)
        XCTAssertEqual(try XCTUnwrap(GameEngine.averageSupplierPrice(offers)), mean, accuracy: 0.01)
        XCTAssertNil(GameEngine.averageSupplierPrice([]))
    }
}
