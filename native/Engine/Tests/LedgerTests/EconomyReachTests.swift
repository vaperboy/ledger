import XCTest
import GameCore
import Production
@testable import Businesses
@testable import Simulation

final class EconomyReachTests: XCTestCase {
    private func farm() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let id = ScenarioTests.start(&e, "farm")
        for _ in 0..<(2 * 7) { _ = e.nextDay() }
        return (e, id)
    }

    func testAnEventNamesTheCompaniesThatMakeOrBuyTheGoods() throws {
        let (e, id) = try farm()
        let line = try XCTUnwrap(FarmFactory.lines(e.state, companyID: id).first)
        let made = try XCTUnwrap(MarketCatalog(state: e.state, data: e.data).production.recipe(line.recipeID)?.outputs.first?.good)
        let touched = e.companiesTouched(goods: [made.rawValue], countryCode: "UK")
        XCTAssertEqual(touched.first { $0.id == id }?.makes, [made])
        XCTAssertTrue(e.companiesTouched(goods: [made.rawValue], countryCode: "NO").isEmpty)
        XCTAssertTrue(e.companiesTouched(goods: [], countryCode: "UK").isEmpty)
        XCTAssertNotNil(e.madeHereRecipe(made))
    }

    func testTheCountryPageSaysHowMuchEachCompanySells() throws {
        var (e, id) = try farm()
        XCTAssertTrue(e.countryReach("UK").isEmpty)
        e.useSharedEconomy(WorldEconomyBoard(json: .object(["countries": .array([.object(["country": .string("UK"), "demand": .number(0.9)])])])))
        XCTAssertLessThan(try XCTUnwrap(e.countryReach("UK").first { $0.id == id }).salesChange, 0)
    }

    func testBuyingAbroadIsSortedByTheLandedPrice() throws {
        var (e, _) = try farm()
        func quote(_ from: String, _ price: Double) -> JSONValue {
            .object(["from": .string(from), "price": .number(price), "freight": .number(2), "duty": .number(1), "days": .number(3)])
        }
        e.useImportQuotes(.object(["to": .string("UK"), "goods": .object(["grain": .array([quote("DE", 9), quote("SE", 5), quote("UK", 1)])])]))
        let offers = e.importOffers(GoodID(rawValue: "grain"))
        XCTAssertEqual(offers.map(\.from), ["SE", "DE"])
        XCTAssertEqual(offers.first?.landed, 8)
        e.clearExportQuotes()
        XCTAssertTrue(e.importOffers(GoodID(rawValue: "grain")).isEmpty)
    }
}
