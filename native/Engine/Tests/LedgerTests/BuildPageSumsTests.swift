import XCTest
import GameCore
import Countries
import Property
import Simulation

final class BuildPageSumsTests: XCTestCase {
    private func ownPlot() throws -> (GameEngine, AssetRef) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 9)
        e.update { s, _, _ in s.cash = 500_000_000 }
        let ref = try e.buyPlot(cityID: e.state.player.cityID, district: "Outskirts", intendedKind: .house).get()
        return (e, ref)
    }

    func testTheMaterialsQuotedForRunningItYourselfAreWhatTheSiteAsksFor() throws {
        var (e, ref) = try ownPlot()
        let quote = try XCTUnwrap(e.buildQuote(plot: ref, kind: .house, floors: 1, luxury: 1, mode: .selfManaged))
        let id = try e.startBuild(plot: ref, kind: .house, floors: 1, mode: .selfManaged).get()
        let project = try XCTUnwrap(e.buildProject(id))
        XCTAssertEqual(quote.materialCost, project.missingMaterialsCost, accuracy: 0.01)
    }

    func testTheQuotedPermitIsAsLongAsTheStartedOne() throws {
        var (e, ref) = try ownPlot()
        let quote = try XCTUnwrap(e.buildQuote(plot: ref, kind: .house, floors: 1, luxury: 1, mode: .selfManaged))
        let id = try e.startBuild(plot: ref, kind: .house, floors: 1, mode: .selfManaged).get()
        XCTAssertEqual(try XCTUnwrap(e.buildProject(id)).permitWeeksLeft, quote.permitWeeks)
    }

    func testShownPartsAddUpToTheShownTotalInAnyCurrency() throws {
        for code in ["NO", "UK", "US", "JP"] {
            let e = try GameEngine.newGame(countryCode: code, playerName: "Tester", seed: 9)
            let currency = e.homeCurrency
            for price in stride(from: 1_000_003.0, to: 1_400_000, by: 7_919) {
                let parts = [price * 0.9, price * 0.04, price - price * 0.9 - price * 0.04]
                let shown = currency.shownParts(parts, total: price)
                let sum = shown.reduce(0) { $0 + ($1 / currency.rate).rounded() }
                XCTAssertEqual(sum, (price / currency.rate).rounded(), "\(code) \(price)")
                XCTAssertEqual((currency.shownDifference(price, [parts[0]]) / currency.rate).rounded(), (price / currency.rate).rounded() - (parts[0] / currency.rate).rounded())
            }
        }
    }
}
