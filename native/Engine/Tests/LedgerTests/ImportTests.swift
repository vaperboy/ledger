import XCTest
import GameCore
import Finance
import PlayerMarket
@testable import Simulation
@testable import Businesses

final class ImportTests: XCTestCase {
    private let timber = GoodID.timber

    func testAnImportCostsTheMarkedUpMarketPriceAndArrivesAfterFiveDays() throws {
        var e = try BuildTestSupport.engine()
        let market = try XCTUnwrap(e.goodsMarketQuote(timber, countryCode: "UK")).price
        let quote = try XCTUnwrap(e.importQuote(timber, quantity: 4))
        XCTAssertEqual(quote.unitPrice, GoodsMarket.landedPrice(timber, market), accuracy: 0.01)
        XCTAssertEqual(quote.days, 5)
        let cash = e.state.cash
        _ = try e.importGoods(timber, quantity: 4).get()
        XCTAssertEqual(cash - e.state.cash, quote.total, accuracy: 0.01)
        XCTAssertEqual(e.state.stockHeld(of: timber), 0)
        for _ in 0..<4 { _ = e.nextDay() }
        XCTAssertEqual(e.state.stockHeld(of: timber), 0)
        for _ in 0..<2 { _ = e.nextDay() }
        XCTAssertEqual(e.state.stockHeld(of: timber), 4)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testImportsGetDearerWithTheirShareOfWhatIsBought() throws {
        var e = try BuildTestSupport.engine()
        let first = try XCTUnwrap(e.importQuote(timber, quantity: 1)).unitPrice
        _ = try e.importGoods(timber, quantity: 50).get()
        let market = try XCTUnwrap(e.goodsMarketQuote(timber, countryCode: "UK")).price
        let second = try XCTUnwrap(e.importQuote(timber, quantity: 1)).unitPrice
        XCTAssertEqual(second, first, accuracy: 0.01)
        XCTAssertEqual(second, GoodsMarket.landedPrice(timber, market), accuracy: 0.01)
        XCTAssertEqual(e.goodsMarketQuote(timber, countryCode: "UK")?.supply, GoodsMarket.householdDemand(timber, countryCode: "UK", countries: e.data.countries), "imports are never supply")
    }

    func testImportsAreNotPossibleWithoutCashOrForServices() throws {
        var e = try BuildTestSupport.engine()
        XCTAssertNil(e.importQuote(GoodID(rawValue: "legal"), quantity: 1))
        e.update { s, _, _ in s.cash = 1 }
        XCTAssertThrowsError(try e.importGoods(timber, quantity: 1).get())
    }

    func testShopsDoNotRunDryWhileTheirImportsTakeFiveDays() throws {
        for trade in ["cafe", "bakery"] {
            var e = try ScenarioTests.engine("UK", seed: 3)
            let id = ScenarioTests.start(&e, trade)
            var dry: [Double] = []
            var days = 0
            var openDays = 0
            while openDays < 13 * 7, days < 400 {
                _ = e.nextDay()
                days += 1
                let co = try XCTUnwrap(e.state.company(id))
                guard co.status == .open else { continue }
                openDays += 1
                if openDays > 7, openDays % 7 == 0 { dry.append(GoodsFlow.lastFill(co)) }
            }
            XCTAssertEqual(dry.count, 12, trade)
            XCTAssertGreaterThan(dry.min() ?? 0, 0.8, "\(trade) \(dry)")
        }
    }

    private func shortfall(covered: Bool) throws -> (paid: Double, express: Double, importCost: Double) {
        var e = try ScenarioTests.engine("UK", seed: 3)
        let id = ScenarioTests.start(&e, "cafe")
        let goods = GoodsFlow.lineGoods(try XCTUnwrap(e.state.company(id))) + (GoodsFlow.plan(try XCTUnwrap(e.state.company(id)))?.weights.map(\.good) ?? [])
        var out = (paid: 0.0, express: 0.0, importCost: 0.0)
        var line = 0.0
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            s.cash = 1_000_000
            s.companies[i].set(GoodsFlow.coveredKey, covered ? .array(goods.map { .string($0.rawValue) }) : .null)
            for good in goods {
                _ = s.takeMarketGoods(owner: s.playerOwner, good: good, quantity: 1_000_000, countryCode: s.companies[i].countryCode, forBusiness: id)
            }
            let before = s.cash
            let used = GoodsFlow.consume(&s, companyIndex: i, valueNeeded: 10_000, availability: 1, World(state: s, data: data))
            out = (before - s.cash + used.open, AccountingLedger.rows(s, businessID: id).filter { $0.label == GoodsFlow.expressLabel }.reduce(0) { $0 - $1.amount }, used.open)
            line = ReportPnL(booksDelta: s.company(id)?.activity.total ?? [:]).costLines.first { $0.id == "express" }?.amount ?? -1
        }
        XCTAssertEqual(line, out.express, accuracy: 1, "the profit and loss read shows express delivery as its own cost")
        return out
    }

    func testAShortfallWithoutOrdersPaysExpressDeliveryAsItsOwnLine() throws {
        let spot = try shortfall(covered: false)
        XCTAssertGreaterThan(spot.importCost, 0)
        XCTAssertEqual(spot.express, spot.importCost * 0.5, accuracy: 3)
        XCTAssertEqual(spot.paid, spot.importCost * 1.5, accuracy: 3)
    }

    func testAShopWithWorkingOrdersNeverPaysExpressDelivery() throws {
        let covered = try shortfall(covered: true)
        XCTAssertGreaterThan(covered.importCost, 0)
        XCTAssertEqual(covered.express, 0)
    }

    func testOrderingShopsPayNoExpressDeliveryInTheirFirstWeeks() throws {
        for trade in ["cafe", "bakery"] {
            var e = try ScenarioTests.engine("UK", seed: 3)
            let id = ScenarioTests.start(&e, trade)
            var days = 0
            var openDays = 0
            while openDays < 13 * 7, days < 400 {
                _ = e.nextDay()
                days += 1
                if e.state.company(id)?.status == .open { openDays += 1 }
            }
            let express = AccountingLedger.rows(e.state, businessID: id).filter { $0.label == GoodsFlow.expressLabel }
            XCTAssertEqual(express.reduce(0) { $0 - $1.amount }, 0, "\(trade): \(express.map { "w\($0.week) \($0.amount)" })")
        }
    }

    func testAStandingOrderPaysTheTopImportPriceSoAShopsGoodsNeverGetCheaperThanListed() throws {
        var e = try ScenarioTests.engine("UK", seed: 3)
        let id = ScenarioTests.start(&e, "cafe")
        for _ in 0..<21 { _ = e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        let goods = GoodsFlow.plan(co)?.weights.map(\.good) ?? []
        var checked = 0
        for good in goods {
            guard let quote = e.goodsMarketQuote(good, countryCode: co.countryCode),
                  let offer = e.state.supplierOfferListings(good: good, countryCode: co.countryCode, world: e.state.marketWorld).first(where: { $0.seller == MarketFiller.owner }) else { continue }
            XCTAssertEqual(offer.unitPrice, GoodsMarket.landedPrice(good, quote.price), accuracy: quote.price * 0.01, good.rawValue)
            checked += 1
        }
        XCTAssertGreaterThan(checked, 0)
    }
}
