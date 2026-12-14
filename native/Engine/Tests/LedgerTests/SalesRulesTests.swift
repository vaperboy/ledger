import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class SalesRulesTests: XCTestCase {
    private func engine(seed: Int = 41) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        return e
    }

    private func openShop(_ e: inout GameEngine, _ trade: String) throws -> Int {
        let id = ScenarioTests.start(&e, trade)
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return id
    }

    private func week(_ e: inout GameEngine) { for _ in 0..<7 { _ = e.nextDay() } }

    func testASettingUpBusinessEarnsNothingForAWeek() throws {
        var e = try engine()
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("no company") }
        let before = e.state.statement.count
        week(&e)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.status, .setup)
        XCTAssertEqual(co.activity.total["rev", default: 0], 0)
        let received = e.state.statement.prefix(max(0, e.state.statement.count - before)).filter { $0.amount > 0 }
        XCTAssertTrue(received.isEmpty, "\(received.map { "\($0.label) \($0.amount)" })")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAShopWithNoStockSellsNoGoods() throws {
        var e = try engine()
        let id = try openShop(&e, "cafe")
        e.update { s, _, _ in
            for record in s.holdings.held(by: s.playerOwner, kind: .stockLot) { try? s.holdings.remove(record.ref) }
            Ledger.set(&s, to: 0)
        }
        week(&e)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.lastWeekUnits, 0)
        XCTAssertEqual(co.lastWeek.revenue, 0)
        XCTAssertEqual(co.activity.total["rev", default: 0], 0)
    }

    func testAProductNotSwitchedOnSellsNothing() throws {
        var e = try engine()
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        week(&e)
        let choices = e.salesItemChoices(companyID: id)
        let kept = try XCTUnwrap(choices.first)
        for choice in choices where choice.id != kept.id { e.setItemOffered(companyID: id, itemID: choice.id, on: false) }
        week(&e)
        week(&e)
        XCTAssertEqual(e.salesItems(companyID: id).map { $0.id }, [kept.id])
        for choice in choices where choice.id != kept.id { e.setItemOffered(companyID: id, itemID: choice.id, on: true) }
        week(&e)
        week(&e)
        XCTAssertEqual(e.salesItems(companyID: id).count, choices.count)
        XCTAssertGreaterThan(try XCTUnwrap(e.state.company(id)).lastWeekUnits, 0)
    }

    func testANewBusinessStartsWithNothingSwitchedOnExceptServices() throws {
        var e = try engine()
        guard case .success(let shop) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("no cafe") }
        XCTAssertFalse(e.salesItemChoices(companyID: shop).isEmpty)
        XCTAssertTrue(e.salesItemChoices(companyID: shop).allSatisfy { !$0.isOffered })
        guard case .success(let wash) = e.startCompany(tradeID: "carclean", cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("no car wash") }
        XCTAssertTrue(e.salesItemChoices(companyID: wash).allSatisfy { $0.isOffered })
    }

    func testEveryStatementLineOverFourWeeksHasAReason() throws {
        var e = try engine()
        _ = try openShop(&e, "cafe")
        _ = try openShop(&e, "bakery")
        for _ in 0..<4 { week(&e) }
        XCTAssertFalse(e.state.statement.isEmpty)
        XCTAssertTrue(e.state.statement.allSatisfy { !$0.label.trimmingCharacters(in: .whitespaces).isEmpty })
        for co in e.state.companies {
            let rows = AccountingLedger.rows(e.state, businessID: co.id)
            XCTAssertTrue(rows.allSatisfy { !$0.label.trimmingCharacters(in: .whitespaces).isEmpty }, co.name)
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testProductsOfCleaningAndTutoringSellWholeUnitsAtTheirPrice() throws {
        for trade in ["carclean", "tutor"] {
            var e = try engine(seed: 43)
            let id = try openShop(&e, trade)
            for _ in 0..<4 {
                week(&e)
                for item in e.salesItems(companyID: id) {
                    XCTAssertEqual(item.weeklyUnits, item.weeklyUnits.rounded(), "\(trade) \(item.name)")
                    XCTAssertEqual(item.weeklyRevenue, item.weeklyUnits * item.weeklyPrice, accuracy: 0.005 * max(1, item.weeklyUnits), "\(trade) \(item.name)")
                    if item.weeklyUnits == 0 { XCTAssertEqual(item.weeklyRevenue, 0, "\(trade) \(item.name)") }
                }
            }
        }
    }
}

extension SalesRulesTests {
    func testNoTradeEarnsWhileSettingUp() throws {
        for trade in Businesses.TradeUnlocks.starterIDs {
            var e = try engine(seed: 47)
            guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { continue }
            var earned: [String] = []
            for _ in 0..<14 {
                let before = e.state.statement.count
                let wasSetup = e.state.company(id)?.status == .setup
                _ = e.nextDay()
                guard wasSetup, e.state.company(id)?.status == .setup else { break }
                earned += e.state.statement.prefix(max(0, e.state.statement.count - before)).filter { $0.amount > 0 }.map { "\($0.label) \($0.amount)" }
            }
            XCTAssertTrue(earned.isEmpty, "\(trade): \(earned)")
            XCTAssertEqual(e.state.company(id)?.activity.total["rev", default: 0] ?? 0, 0, trade)
        }
    }
}

extension SalesRulesTests {
    func testAnAddedItemIsListedWithItsOwnSwitch() throws {
        var e = try engine()
        let id = try openShop(&e, "cafe")
        let before = e.salesItemChoices(companyID: id).count
        XCTAssertEqual(e.addSalesItem(companyID: id, name: "House special", isService: false), .applied)
        let added = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.name == "House special" })
        XCTAssertEqual(e.salesItemChoices(companyID: id).count, before + 1)
        e.setItemOffered(companyID: id, itemID: added.id, on: false)
        XCTAssertEqual(e.salesItemChoices(companyID: id).first { $0.id == added.id }?.isOffered, false)
        XCTAssertFalse(e.salesItems(companyID: id).contains { $0.id == added.id })
        e.setItemOffered(companyID: id, itemID: added.id, on: true)
        XCTAssertTrue(e.salesItems(companyID: id).contains { $0.id == added.id })
    }
}
