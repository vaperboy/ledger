import XCTest
import GameCore
import Businesses
import Simulation

final class NearbyShopPricesTests: XCTestCase {
    func testOnlyRealPlayersShopsAreListedAndAtMostTwo() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        e.update { s, _, _ in s.cash = 40_000_000 }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("start") }
        let co = try XCTUnwrap(e.state.company(id))
        let key = Competitors.key(co)
        func member(_ name: String, _ real: Bool, _ factor: Double, _ strength: Double) -> JSONValue {
            .object(["pid": .string(name), "nm": .string(name), "ow": .string(name), "sz": 1, "st": .number(strength), "ag": 0.5, "pf": .number(factor), "an": .number(factor), "fo": 1, "w0": 0, "re": .bool(real)])
        }
        e.update { s, _, _ in
            var markets = s.rest[StateKey.cityMarkets] ?? .object([:])
            markets[key] = .object(["cp": .array([member("Computer", false, 1, 3), member("Corner Cup", true, 0.92, 2), member("Lina Bakes", true, 1.08, 1), member("Third", true, 1, 0.5)])])
            s.rest[StateKey.cityMarkets] = markets
        }
        let shops = e.nearbyShopPrices(companyID: id, marketPrice: 10)
        XCTAssertEqual(shops.map(\.name), ["Corner Cup", "Lina Bakes"])
        XCTAssertEqual(shops.map(\.price), [9.2, 10.8])
    }

    func testWithNoRealPlayersThereIsNothingToShow() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        e.update { s, _, _ in s.cash = 40_000_000 }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("start") }
        XCTAssertTrue(e.nearbyShopPrices(companyID: id, marketPrice: 10).isEmpty)
    }
}
