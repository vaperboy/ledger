import XCTest
import GameCore
@testable import Businesses
import Simulation

final class ItemMarketTests: XCTestCase {
    private func engine() throws -> (GameEngine, Luxury.Item) {
        var e = try ScenarioTests.engine("NO", seed: 3)
        e.update { s, _, _ in s.cash = 2_000_000_000 }
        return (e, try XCTUnwrap(Luxury.categories.first?.items.first))
    }

    private func board(_ item: Luxury.Item, times: Double) -> ItemMarketBoard {
        let price = item.price * times
        return ItemMarketBoard(country: "NO", items: [ItemMarketQuote(key: ItemMarket.luxuryKey(item.id), price: price, base: item.price, buy: price, sell: price * 0.97, estimated: false)])
    }

    func testAShortageMakesItDearerAndASurplusCheaper() throws {
        var (e, item) = try engine()
        XCTAssertEqual(e.luxuryPrice(itemID: item.id), item.price)
        e.applyItemPrices(board(item, times: 1.5))
        XCTAssertEqual(e.luxuryPrice(itemID: item.id), (item.price * 1.5).rounded())
        e.applyItemPrices(board(item, times: 0.6))
        XCTAssertEqual(e.luxuryPrice(itemID: item.id), (item.price * 0.6).rounded())
        e.applyItemPrices(board(item, times: 100))
        XCTAssertEqual(e.luxuryPrice(itemID: item.id), (item.price * 3).rounded())
    }

    func testBuyingAndSellingAtOnceNeverMakesMoneyAtAnyPrice() throws {
        for times in [0.5, 1, 1.7, 3] {
            var (e, item) = try engine()
            e.applyItemPrices(board(item, times: times))
            let before = e.state.cash
            XCTAssertEqual(e.buyLuxury(itemID: item.id), .ok)
            let piece = try XCTUnwrap(e.luxuryPieces.last)
            _ = e.sellLuxury(pieceID: piece.id)
            XCTAssertLessThan(e.state.cash, before, "at \(times)")
        }
    }

    func testBoughtAndSoldPiecesAreReportedToTheMarket() throws {
        var (e, item) = try engine()
        XCTAssertEqual(e.buyLuxury(itemID: item.id), .ok)
        let piece = try XCTUnwrap(e.luxuryPieces.last)
        _ = e.sellLuxury(pieceID: piece.id)
        e.update { s, _, _ in s.week += 1 }
        let line = try XCTUnwrap(e.goodsWeekReport?.goods[ItemMarket.luxuryKey(item.id)])
        XCTAssertEqual(line.bought, 1, accuracy: 0.0001)
        XCTAssertEqual(line.produced, 1, accuracy: 0.0001)
    }

    func testWithoutAServerPriceTheGameKeepsTheCataloguePriceAndSaysNothingIsKnown() throws {
        let (e, item) = try engine()
        XCTAssertNil(e.marketQuote(ItemMarket.luxuryKey(item.id)))
        XCTAssertEqual(e.luxuryPrice(itemID: item.id), item.price)
    }
}
