import XCTest
import GameCore
import Countries
import PlayerMarket
import Production
import Finance
@testable import Businesses
@testable import Simulation

final class ExportSalesTests: XCTestCase {
    private let grain = GoodID(rawValue: "grain")

    private func migration() throws -> String {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try String(contentsOf: root.appendingPathComponent("supabase/migrations/0281_trade_between_countries.sql"), encoding: .utf8)
    }

    private func matches(_ pattern: String, _ text: String) throws -> [[String]] {
        let found = try NSRegularExpression(pattern: pattern).matches(in: text, range: NSRange(text.startIndex..., in: text))
        return found.map { match in (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } } }
    }

    func testServerAndGameShareOneFreightAndDutyTable() throws {
        let sql = try migration()
        let rules = GoodsMarket.rules.trade
        let server = Dictionary(uniqueKeysWithValues: try matches("\\('trade\\.([a-z_]+)', ([0-9.]+),", sql).map { ($0[0], Double($0[1]) ?? -1) })
        for distance in ["near", "regional", "far"] {
            XCTAssertEqual(server["freight_" + distance], rules.freightPerCubicMetre[distance], distance)
            XCTAssertEqual(server["days_" + distance], rules.days[distance].map(Double.init), distance)
        }
        for priceClass in ["raw", "processed", "finished"] { XCTAssertEqual(server["duty_" + priceClass], rules.duty[priceClass], priceClass) }
        XCTAssertEqual(server["handling"], rules.handling)
        XCTAssertEqual(server["near_duty"], rules.nearDutyFactor)

        let catalogue = try XCTUnwrap(GoodsUse.catalogue)
        let block = try XCTUnwrap(sql.components(separatedBy: "insert into private.trade_goods").last?.components(separatedBy: ") as v (good, volume)").first)
        let volumes = Dictionary(uniqueKeysWithValues: try matches("\\('([A-Za-z]+)', ([0-9.]+)\\)", block).map { ($0[0], Double($0[1]) ?? -1) })
        for good in catalogue.goods where GoodsMarket.priceClass(of: good.id) != nil {
            XCTAssertEqual(volumes[good.id.rawValue], good.volume, good.id.rawValue)
        }
    }

    func testServerAndGameAgreeOnDistances() throws {
        let data = try ScenarioTests.engine("NO", seed: 3).data
        let regions = RegionTable(book: data.countries)
        let listed = Dictionary(uniqueKeysWithValues: try matches("\\('([A-Z]{2})', '([A-Za-z ]+)'\\)", try migration()).map { ($0[0], $0[1]) })
        let between: Set<[String]> = [["Europe", "Middle East"], ["Americas", "Asia and Pacific"]]
        for a in data.countries.countries {
            for b in data.countries.countries where a.code != b.code {
                let x = try XCTUnwrap(listed[a.code], a.code)
                let y = try XCTUnwrap(listed[b.code], b.code)
                let expected = x == y ? "near" : between.contains([x, y]) || between.contains([y, x]) ? "regional" : "far"
                XCTAssertEqual(regions.distance(from: a.code, to: b.code).rawValue, expected, a.code + b.code)
            }
        }
    }

    func testBuyingFromAnotherCountryPaysTheSameFreightAndDuty() throws {
        let e = try ScenarioTests.engine("NO", seed: 3)
        let catalog = MarketCatalog(state: e.state, data: e.data)
        let timber = GoodID(rawValue: "timber")
        let quote = try XCTUnwrap(DeliveryPlanner.quote(kind: .goods, units: 10, fromCountryCode: "DE", toCountryCode: "NO",
                                                        distance: catalog.regions.distance(from: "DE", to: "NO"), logistics: BuyerLogistics(),
                                                        tariff: catalog.tariff, good: timber, unitPrice: 20_000))
        let volume = try XCTUnwrap(catalog.production.good(timber)?.volume)
        let abroad = TradeRoutes.quote(to: "NO", price: 20_000, volume: volume, priceClass: "processed", distance: "near", room: 10)
        XCTAssertEqual(quote.shippingCost, (abroad.freight + abroad.duty) * 10, accuracy: 0.01)
        XCTAssertEqual(quote.days, abroad.days)
    }

    private func farmWithGrain() throws -> (engine: GameEngine, farm: AssetRef) {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        _ = try e.placeStock(good: grain, quantity: 900, building: setup.farm).get()
        return (e, setup.farm)
    }

    private func quotes(_ e: inout GameEngine) {
        let home = e.state.homeCountryCode
        let line: JSONValue = .object(["to": .string("JP"), "price": .number(1_000_000), "freight": .number(1), "duty": .number(1), "days": .number(5), "room": .number(300)])
        e.useExportQuotes(.object(["from": .string(home), "goods": .object([grain.rawValue: .array([line])])]))
    }

    private func answer(_ request: ExportRequest, units: Double, amount: Double) -> JSONValue {
        let rows: [JSONValue] = units > 0 ? request.lines.map {
            .object(["good": .string($0.good.rawValue), "from": .string($0.from), "to": .string($0.to), "units": .number(units), "amount": .number(amount)])
        } : []
        return .object(["request": .string(request.id), "currency": .string("NOK"), "lines": .array(rows)])
    }

    func testGoodsSoldAbroadAreBookedExactlyAsTheServerAnswers() throws {
        var (e, farm) = try farmWithGrain()
        quotes(&e)
        e.requestExport(id: "one", good: grain, quantity: 900, building: farm, aboveHomePrice: true)
        let request = try XCTUnwrap(e.pendingExport)
        XCTAssertEqual(request.lines.map(\.units), [300])
        XCTAssertEqual(e.state.sellableUnits(of: grain, countryCode: e.state.homeCountryCode, building: farm), 600, accuracy: 0.001)
        let cash = e.state.cash
        let paid = e.bookExports(answer(request, units: 200, amount: 5_000))
        XCTAssertEqual(paid.units, 200, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, cash + 5_000, accuracy: 0.01)
        XCTAssertNil(e.pendingExport)
        XCTAssertEqual(e.state.stock(of: grain, in: farm), 700, accuracy: 0.001)
        XCTAssertEqual(e.bookExports(answer(request, units: 200, amount: 5_000)).units, 0)
        XCTAssertEqual(e.state.cash, cash + 5_000, accuracy: 0.01)
    }

    func testARefusedLineGivesNoMoney() throws {
        var (e, farm) = try farmWithGrain()
        quotes(&e)
        e.requestExport(id: "two", good: grain, quantity: 100, building: farm, aboveHomePrice: true)
        let request = try XCTUnwrap(e.pendingExport)
        let cash = e.state.cash
        XCTAssertEqual(e.bookExports(answer(request, units: 0, amount: 0)).amount, 0)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
        XCTAssertEqual(e.state.stock(of: grain, in: farm), 900, accuracy: 0.001)
        XCTAssertNil(e.pendingExport)
    }

    func testWithoutTheServerGoodsSellAtHomeOnly() throws {
        var (e, farm) = try farmWithGrain()
        e.requestExport(id: "three", good: grain, quantity: 900, building: farm, aboveHomePrice: false)
        XCTAssertNil(e.pendingExport)
        quotes(&e)
        e.clearExportQuotes()
        e.setAutoSell(grain, on: true)
        e.requestLeftoverExports(id: "four")
        XCTAssertNil(e.pendingExport)
        XCTAssertNil(e.bestExport(grain))
    }

    private func shippedAnswer(_ request: ExportRequest, units: Double, amount: Double, arrivesAt: Double) -> JSONValue {
        let rows: [JSONValue] = request.lines.map {
            .object(["good": .string($0.good.rawValue), "from": .string($0.from), "to": .string($0.to), "units": .number(units), "amount": .number(amount),
                     "shipment": .string(request.id + ":1"), "days": .number(5), "arrivesAt": .number(arrivesAt)])
        }
        return .object(["request": .string(request.id), "currency": .string("NOK"), "lines": .array(rows)])
    }

    private func arrival(_ ref: String, amount: Double) -> OnlineSettlement {
        OnlineSettlement(id: "settled-" + ref, amount: 0, currency: "NOK", kind: "export_sale", label: "Payment for goods sold abroad",
                         meta: .object(["shipment": .string(ref)]), accountAmount: amount)
    }

    func testExportMoneyArrivesWithTheGoodsAndTheBooksStayBalanced() throws {
        var (e, farm) = try farmWithGrain()
        quotes(&e)
        e.requestExport(id: "sea", good: grain, quantity: 300, building: farm, aboveHomePrice: true)
        let request = try XCTUnwrap(e.pendingExport)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        let cash = e.state.cash
        let worth = Valuation.netWorth(e.state, trades: e.data.catalog).total
        let booked = OnlineSettlements.walletBooked(e.state)
        let now = 1_000_000.0
        XCTAssertEqual(e.bookExports(shippedAnswer(request, units: 300, amount: 5_000, arrivesAt: now + 5 * 86_400)).units, 300, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001, "nothing is paid while the goods travel")
        XCTAssertEqual(OnlineSettlements.walletBooked(e.state), booked)
        XCTAssertEqual(e.state.stock(of: grain, in: farm), 600, accuracy: 0.001)
        XCTAssertEqual(Valuation.netWorth(e.state, trades: e.data.catalog).total, worth, accuracy: 1, "goods on the way are still yours at cost")
        let sent = try XCTUnwrap(e.exportsOnTheWay.first)
        XCTAssertEqual(sent.daysLeft(now: now), 5)
        XCTAssertEqual(sent.daysLeft(now: now + 4.5 * 86_400), 1)
        XCTAssertEqual(sent.daysLeft(now: now + 6 * 86_400), 0)
        XCTAssertEqual(sent.expected, 5_000, accuracy: 0.001)

        e.bookOnlineSettlements([arrival(sent.id, amount: 5_000)])
        XCTAssertEqual(e.state.cash, cash + 5_000, accuracy: 0.01)
        let homeRate = try XCTUnwrap(e.data.countries[e.state.homeCountryCode]).fx
        XCTAssertEqual(OnlineSettlements.walletBooked(e.state), booked + 5_000 / homeRate, accuracy: 0.01)
        XCTAssertTrue(e.exportsOnTheWay.isEmpty)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        e.bookOnlineSettlements([arrival(sent.id, amount: 5_000)])
        XCTAssertEqual(e.state.cash, cash + 5_000, accuracy: 0.01, "the same settlement is booked once")
    }
}
