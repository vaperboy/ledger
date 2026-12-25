import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class LocalGoodsTests: XCTestCase {
    private func shop(_ trade: String = "cafe") throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, trade)
        ScenarioTests.play(&e, days: 14)
        return (e, id)
    }

    private func items(_ e: GameEngine, _ id: Int) -> [SalesItem] { e.salesItems(companyID: id) }

    private func allLocal(_ e: inout GameEngine, _ id: Int) {
        for item in items(e, id) { XCTAssertEqual(e.setItemLocal(companyID: id, itemID: item.id, local: true), .applied) }
    }

    private func cost(_ e: GameEngine, _ id: Int, value: Double) throws -> (total: Double, share: Double) {
        var x = e
        var total = 0.0
        x.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            let w = World(state: s, data: d)
            total = GoodsFlow.consume(&s, companyIndex: i, valueNeeded: value, availability: 1, w).total
        }
        return (total, LocalGoods.share(try XCTUnwrap(e.state.company(id))))
    }

    func testAnOldSaveBuysAsBefore() throws {
        let (e, id) = try shop()
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        XCTAssertEqual(LocalGoods.share(co), 0)
        XCTAssertEqual(LocalGoods.costFactor(co, bd), 1)
        XCTAssertEqual(LocalGoods.quality(co, bd), 0)
        XCTAssertTrue(co.value("items27").array.allSatisfy { $0["loc"].isNull })
    }

    func testBothCostsAreShownAndTheChoiceChangesTheItemCost() throws {
        var (e, id) = try shop()
        let item = try XCTUnwrap(items(e, id).first)
        let before = try XCTUnwrap(e.itemSource(companyID: id, itemID: item.id))
        XCTAssertFalse(before.isLocal)
        XCTAssertGreaterThan(before.localGoodsCost, before.usualGoodsCost)
        XCTAssertLessThan(before.localDays, before.usualDays)
        XCTAssertEqual(before.usualUnitCost, try XCTUnwrap(e.itemPage(companyID: id, itemID: item.id)).unitCost, accuracy: 1e-6)
        XCTAssertEqual(e.setItemLocal(companyID: id, itemID: item.id, local: true), .applied)
        let after = try XCTUnwrap(e.itemSource(companyID: id, itemID: item.id))
        XCTAssertTrue(after.isLocal)
        XCTAssertEqual(after.localUnitCost, before.localUnitCost, accuracy: 1e-6)
        XCTAssertEqual(after.usualUnitCost, before.usualUnitCost, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(e.itemPage(companyID: id, itemID: item.id)).unitCost, before.localUnitCost, accuracy: 1e-6)
        XCTAssertEqual(e.setItemLocal(companyID: id, itemID: item.id, local: false), .applied)
        XCTAssertEqual(try XCTUnwrap(e.itemPage(companyID: id, itemID: item.id)).unitCost, before.usualUnitCost, accuracy: 1e-6)
    }

    func testLocalGoodsCostTheLocalPriceAndNeedNoStock() throws {
        var (e, id) = try shop()
        allLocal(&e, id)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let w = World(state: e.state, data: e.data)
        let value = 10_000.0
        let plan = try XCTUnwrap(GoodsFlow.plan(co))
        let expected = GoodsFlow.needs(valueAtReference: value, plan: plan, co, w).reduce(0) { sum, need in
            sum + need.quantity * GoodsMarket.localPrice(e.state, need.good, countryCode: co.countryCode, listPrice: GoodsUse.unitPrice(need.good, co, w))
        }
        let paid = try cost(e, id, value: value)
        XCTAssertEqual(paid.share, 1, accuracy: 1e-9)
        XCTAssertEqual(paid.total, expected, accuracy: 0.01)
        XCTAssertEqual(GoodsFlow.fill(e.state, co, valueNeeded: value, w), 1, accuracy: 0.001)
        let left = Set(OverheadShape.lines(bd.id).map(\.good))
        for need in GoodsFlow.weeklyUnits(co, bd, w) where !left.contains(need.good) { XCTAssertEqual(need.quantity, 0, accuracy: 1e-9) }
    }

    func testLocalGoodsLiftQualityAndCostRealMoneyOverMonths() throws {
        var (usual, id) = try shop()
        var local = usual
        allLocal(&local, id)
        ScenarioTests.play(&usual, days: 7 * 26)
        ScenarioTests.play(&local, days: 7 * 26)
        let a = try XCTUnwrap(usual.state.company(id)), b = try XCTUnwrap(local.state.company(id))
        XCTAssertGreaterThan(b.quality, a.quality + 1)
        XCTAssertGreaterThan(b.reputation, a.reputation)
        XCTAssertGreaterThan(b.lastWeek.cogs / max(1, b.lastWeek.revenue), a.lastWeek.cogs / max(1, a.lastWeek.revenue))
        XCTAssertTrue(Ledger.gaps(local.state).isEmpty, "\(Ledger.gaps(local.state))")
    }

    func testTheChoiceSurvivesASaveAndPriceChanges() throws {
        var (e, id) = try shop()
        let item = try XCTUnwrap(items(e, id).first)
        XCTAssertEqual(e.setItemLocal(companyID: id, itemID: item.id, local: true), .applied)
        _ = e.setItemPrice(companyID: id, itemID: item.id, price: item.marketPrice * 1.1)
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertTrue(try XCTUnwrap(LocalGoods.source(state, companyID: id, itemID: item.id, data: e.data)).isLocal)
    }

    func testFuelIsNeverLocal() throws {
        let (e, id) = try shop("taxi")
        XCTAssertNil(e.itemSource(companyID: id, itemID: try XCTUnwrap(items(e, id).first).id))
    }
}
