import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class SupplyByHandTests: XCTestCase {
    private func cafe(managed: Bool = false, seed: Int = 61) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open; }; if managed { s.appointManager(personID: 999_999, ofBusiness: id, monthlyWage: 0) } }
        e.supplierPickCheapest(companyID: id)
        emptyShelves(&e)
        return (e, id)
    }

    private func emptyShelves(_ e: inout GameEngine) {
        e.update { s, _, _ in
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) where r.detail[MarketStockDetail.quantity] != nil { _ = try? s.holdings.remove(r.ref) }
        }
    }

    private func delivered(_ e: GameEngine, _ id: Int) -> Int {
        SupplierBook.contracts(e.state, companyID: id).filter { !ServiceHelp.isService($0.good) }.reduce(0) { $0 + $1.delivered }
    }

    private func runSlot(_ e: inout GameEngine, _ id: Int) {
        let slot = GameCalendar.slot(ofCompany: id)
        e.update { s, _, _ in s.day = slot }
        e.runCompanyModels(day: slot)
    }

    func testWithoutAManagerTheWeekBuysNothing() throws {
        var (e, id) = try cafe()
        let before = delivered(e, id)
        runSlot(&e, id)
        XCTAssertEqual(delivered(e, id), before)
    }

    func testWithAManagerTheGoodsComeByThemselves() throws {
        var (e, id) = try cafe(managed: true)
        let before = delivered(e, id)
        runSlot(&e, id)
        XCTAssertGreaterThan(delivered(e, id), before)
        XCTAssertTrue(try XCTUnwrap(e.supplyOutlook(companyID: id)).short.isEmpty)
        XCTAssertTrue(e.supplyAlerts().isEmpty)
    }

    func testTheOutlookSaysWhatRunsOutAndTheLastDayToOrder() throws {
        let (e, id) = try cafe()
        let outlook = try XCTUnwrap(e.supplyOutlook(companyID: id))
        XCTAssertTrue(outlook.byHand)
        XCTAssertFalse(outlook.short.isEmpty)
        let line = try XCTUnwrap(outlook.short.first)
        XCTAssertEqual(line.orderByDays, line.runsOutInDays - line.leadDays)
        XCTAssertTrue((1 ... 2).contains(line.leadDays))
        XCTAssertFalse(outlook.lines.contains { ServiceHelp.isService($0.good) })
        XCTAssertEqual(e.supplyAlerts().map(\.companyID), [id])
    }

    func testOneTapOrdersEverythingShortOnceAndTheBooksBalance() throws {
        var (e, id) = try cafe()
        let cash = e.state.cash
        let quoted = e.shortSupplyCost(companyID: id)
        XCTAssertEqual(e.state.cash, cash)
        let first = e.orderShortSupplies(companyID: id)
        XCTAssertGreaterThan(first.orders, 0)
        XCTAssertEqual(first.paid, quoted, accuracy: 0.01)
        XCTAssertEqual(cash - e.state.cash, first.paid, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        XCTAssertTrue(try XCTUnwrap(e.supplyOutlook(companyID: id)).short.isEmpty)
        let paidAfter = e.state.cash
        let second = e.orderShortSupplies(companyID: id)
        XCTAssertEqual(second.orders, 0)
        XCTAssertNotNil(second.refusal)
        XCTAssertEqual(e.state.cash, paidAfter)
    }

    func testAnOrderArrivesAfterItsWaitingTimeAndNoEarlier() throws {
        var (e, id) = try cafe()
        let result = e.orderShortSupplies(companyID: id)
        XCTAssertGreaterThan(result.arrivesInDays, 0)
        let onTheWay = try XCTUnwrap(e.supplyOutlook(companyID: id)).lines.reduce(0) { $0 + $1.onTheWay }
        XCTAssertEqual(onTheWay, result.units)
        XCTAssertEqual(try XCTUnwrap(e.supplyOutlook(companyID: id)).lines.reduce(0) { $0 + $1.onHand }, 0)
        for _ in 0 ..< 2 { _ = e.nextDay() }
        XCTAssertEqual(try XCTUnwrap(e.supplyOutlook(companyID: id)).lines.reduce(0) { $0 + $1.onTheWay }, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testNothingOrderedArrivesLaterThanThePagePromised() throws {
        for seed in [11, 23, 37, 61] {
            for trade in ["cafe", "boutique", "restaurant"] {
                var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed, computerPlayers: .full)
                e.update { s, _, _ in Ledger.move(&s, 2_000_000, why: "Test funds"); s.rest["ldr"] = nil }
                let id = ScenarioTests.start(&e, trade)
                _ = e.openCompany(companyID: id)
                e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
                e.supplierPickCheapest(companyID: id)
                emptyShelves(&e)
                let promised = try XCTUnwrap(e.supplyOutlook(companyID: id)).short
                let before = e.state.marketWorld.deliveries.count
                e.orderShortSupplies(companyID: id)
                for delivery in e.state.marketWorld.deliveries.dropFirst(before) {
                    let line = try XCTUnwrap(promised.first { $0.good == delivery.good })
                    XCTAssertLessThanOrEqual(delivery.arrivesOnDay - e.state.marketToday, line.leadDays, "\(trade) \(seed) \(line.name)")
                }
            }
        }
    }

    func testAGoodRunsOutWhenItNoLongerCoversAWeekOfSales() throws {
        var (e, id) = try cafe()
        let slot = GameCalendar.slot(ofCompany: id)
        e.update { s, _, _ in s.day = (slot + 4) % 7 }
        let line = try XCTUnwrap(try XCTUnwrap(e.supplyOutlook(companyID: id)).lines.first)
        let code = try XCTUnwrap(e.state.company(id)).countryCode
        e.update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: line.good, quantity: line.perWeek + 1, unitCost: 1, countryCode: code, forBusiness: id) }
        let stocked = try XCTUnwrap(e.supplyOutlook(companyID: id)?.lines.first { $0.good == line.good })
        XCTAssertEqual(stocked.runsOutInDays, 3)
        XCTAssertTrue(stocked.isShort)
        XCTAssertEqual(stocked.orderByDays, 3 - stocked.leadDays)
    }

    func testOrderingOnTheLastDayNamedSellsAsMuchAsOrderingEarly() throws {
        var early = 0.0, onTheDay = 0.0
        for seed in [11, 23, 37] {
            for waits in [false, true] {
                var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed, computerPlayers: .full)
                e.update { s, _, _ in s.rest["ldr"] = nil }
                let id = ScenarioTests.start(&e, "boutique")
                _ = e.openCompany(companyID: id)
                e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
                for _ in 0 ..< 30 {
                    if e.supplyAlerts().contains(where: { !waits || ($0.lastOrderInDays ?? 9) <= 0 }) { e.orderShortSupplies(companyID: id) }
                    _ = e.nextDay()
                }
                let revenue = e.state.company(id)?.activity.total["rev"] ?? 0
                if waits { onTheDay += revenue } else { early += revenue }
            }
        }
        XCTAssertGreaterThan(onTheDay, early * 0.95)
    }

    func testASellerThatCannotDeliverAsksWhatToDo() throws {
        var (e, id) = try cafe()
        let real = try XCTUnwrap(SupplierBook.contracts(e.state, companyID: id).first { $0.good.rawValue == "milk" })
        let late = SupplierContract(id: real.id, companyID: id, good: real.good, source: .seller("late-seller"), sellerName: "Late Dairy",
                                    unitPrice: real.unitPrice, unitsPerWeek: real.unitsPerWeek, startWeek: real.startWeek, endWeek: real.endWeek)
        e.update { s, _, _ in _ = SupplierBook.put(&s, late) }
        let result = e.orderSupply(companyID: id, good: real.good)
        XCTAssertEqual(result.orders, 0)
        let m = try XCTUnwrap(e.state.messages.first { $0.status == "open" && $0.actionID == SupplierFailure.action })
        XCTAssertEqual(m.options.map { $0["do"].string }, ["once", "switch", "wait"])
        var today = e
        let cash = today.state.cash
        XCTAssertTrue(today.answer(messageID: m.id, option: 0))
        XCTAssertLessThan(today.state.cash, cash)
        XCTAssertGreaterThan(try XCTUnwrap(today.supplyOutlook(companyID: id)?.lines.first { $0.good == real.good }).onHand, 0)
        XCTAssertTrue(Ledger.gaps(today.state).isEmpty)
        XCTAssertTrue(e.answer(messageID: m.id, option: 1))
        let line = try XCTUnwrap(e.supplyOutlook(companyID: id)?.lines.first { $0.good == real.good })
        XCTAssertGreaterThan(line.onTheWay, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testALateOrderStillRunsTheDayAndTheShortGoodsSellLess() throws {
        var (e, id) = try cafe()
        let slot = GameCalendar.slot(ofCompany: id)
        e.update { s, _, _ in s.day = (slot + 6) % 7 }
        let line = try XCTUnwrap(try XCTUnwrap(e.supplyOutlook(companyID: id)).short.first { $0.leadDays == 2 } ?? e.supplyOutlook(companyID: id)?.short.first)
        XCTAssertEqual(line.runsOutInDays, 0)
        XCTAssertTrue(line.isLate)
        let company = try XCTUnwrap(e.state.company(id))
        let trade = try XCTUnwrap(e.data.catalog[company.type])
        XCTAssertLessThan(GoodsFlow.availability(e.state, company, trade, World(state: e.state, data: e.data)), 1)
        _ = e.nextDay()
        XCTAssertFalse(e.state.isGameOver)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAnOldSaveKeepsItsStockAndDealsAndIsToldOnce() throws {
        var (e, id) = try cafe()
        e.orderShortSupplies(companyID: id)
        for _ in 0 ..< 8 { _ = e.nextDay() }
        e.update { s, _, _ in s.rest[SupplyOrders.ruleKey] = nil; s.messages.removeAll() }
        let saved = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: saved)
        e.update { s, _, _ in s = back }
        let deals = SupplierBook.contracts(e.state, companyID: id).map(\.sellerID)
        _ = e.nextDay()
        _ = e.nextDay()
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: id).map(\.sellerID), deals)
        XCTAssertEqual(e.state.messages.filter { $0.title == "You now order supplies yourself" }.count, 1)
    }

    func testANewGameIsNotToldAboutAChange() throws {
        var (e, _) = try cafe()
        for _ in 0 ..< 10 { _ = e.nextDay() }
        XCTAssertFalse(e.state.messages.contains { $0.title == "You now order supplies yourself" })
    }
}
