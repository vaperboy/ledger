import XCTest
import GameCore
@testable import Businesses
import Production
@testable import Simulation

final class GoodsMarketServerPriceTests: XCTestCase {
    private let timber = GoodID(rawValue: "timber")

    private func migration() throws -> String {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try ["0195_goods_prices_match_the_game", "0198_farm_factory_goods"]
            .map { try String(contentsOf: root.appendingPathComponent("supabase/migrations/\($0).sql"), encoding: .utf8) }.joined()
    }

    private func state() throws -> GameState { try ScenarioTests.engine("NO", seed: 3).state }

    func testServerStartsFromTheCataloguePrices() throws {
        let sql = try migration()
        let catalogue = try XCTUnwrap(GoodsUse.catalogue)
        let priced = catalogue.goods.filter { GoodsMarket.priceClass(of: $0.id) != nil }
        XCTAssertFalse(priced.isEmpty)
        for good in priced {
            XCTAssertTrue(sql.contains("('\(good.id.rawValue)', \(good.basePrice.formatted(.number.grouping(.never).precision(.fractionLength(0...4)).locale(Locale(identifier: "en_US")))))"), good.id.rawValue)
        }
    }

    func testBoardAppliesOnePriceAndImportShare() throws {
        let data = Data(#"{"country":"NO","currency":"NOK","goods":[{"good":"timber","price":21000,"demand":12,"supply":8,"importShare":1,"class":"processed"},{"good":"steel","price":null}]}"#.utf8)
        let board = try JSONDecoder().decode(GoodsMarketBoard.self, from: data)
        XCTAssertEqual(board.quotes.map(\.good), [timber])
        var game = try state()
        GoodsMarket.apply(&game, quotes: board.quotes)
        XCTAssertEqual(GoodsMarket.price(game, timber, countryCode: "NO", listPrice: 19_000), 21_000)
        XCTAssertEqual(GoodsMarket.importPrice(game, timber, countryCode: "NO", listPrice: 19_000), 21_000 * GoodsMarket.rules.importMarkupHigh, accuracy: 0.001)
        GoodsMarket.apply(&game, quotes: [])
        XCTAssertEqual(GoodsMarket.price(game, timber, countryCode: "NO", listPrice: 19_000), 19_000)
    }

    func testAFinishedWeekIsReportedOnce() throws {
        var game = try state()
        XCTAssertNil(GoodsMarket.weekReport(game, countryCode: "NO"))
        GoodsMarket.imported(&game, timber, "NO", units: 5)
        GoodsMarket.unmet(&game, timber, "NO", units: 2)
        GoodsMarket.produced(&game, timber, "NO", units: 3)
        GoodsMarket.bought(&game, timber, "SE", units: 9)
        XCTAssertNil(GoodsMarket.weekReport(game, countryCode: "NO"))
        game.week += 1
        let report = try XCTUnwrap(GoodsMarket.weekReport(game, countryCode: "NO"))
        XCTAssertEqual(report.week, game.week - 1)
        XCTAssertEqual(report.goods.keys.sorted(), ["timber"])
        let line = try XCTUnwrap(report.goods["timber"])
        XCTAssertEqual([line.bought, line.wanted, line.produced, line.imported], [5, 2, 3, 5])
        GoodsMarket.bought(&game, timber, "NO", units: 1)
        XCTAssertEqual(GoodsMarket.weekReport(game, countryCode: "NO"), report)
    }

    func testWeeksOlderThanTheReportWindowAreDropped() throws {
        var game = try state()
        for _ in 0 ..< 40 {
            GoodsMarket.bought(&game, timber, "NO", units: 12)
            game.week += 1
        }
        let report = try XCTUnwrap(GoodsMarket.weekReport(game, countryCode: "NO"))
        XCTAssertEqual(try XCTUnwrap(report.goods["timber"]).bought, 12, accuracy: 0.0001)
    }

    func testEveryFinishedWeekSinceTheLastReportIsCounted() throws {
        var game = try state()
        GoodsMarket.bought(&game, timber, "NO", units: 6)
        game.week += 1
        GoodsMarket.bought(&game, timber, "NO", units: 3)
        game.week += 2
        let report = try XCTUnwrap(GoodsMarket.weekReport(game, countryCode: "NO"))
        XCTAssertEqual(report.week, game.week - 2)
        XCTAssertEqual(try XCTUnwrap(report.goods["timber"]).bought, 3, accuracy: 0.0001)
        GoodsMarket.markReported(&game, week: report.week)
        XCTAssertNil(GoodsMarket.weekReport(game, countryCode: "NO"))
    }
}
