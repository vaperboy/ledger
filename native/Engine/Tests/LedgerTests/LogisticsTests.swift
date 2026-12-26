import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Events
import Simulation

final class LogisticsTests: XCTestCase {

    func testDistancesAreSensible() {
        XCTAssertEqual(TransportCost.distanceKm(from: "UK", to: "UK"), TransportCost.minimumKm)
        let ltDe = TransportCost.distanceKm(from: "LT", to: "DE")
        XCTAssertTrue(ltDe > 500 && ltDe < 900, "\(ltDe)")
        XCTAssertGreaterThan(TransportCost.distanceKm(from: "UK", to: "AU"), 15000)
        XCTAssertEqual(TransportCost.distanceKm(from: "DE", to: "FR"), TransportCost.distanceKm(from: "FR", to: "DE"), accuracy: 0.001)
    }

    func testBordersAndModes() {
        XCTAssertFalse(TransportCost.crossesBorder(from: "DE", to: "FR"))
        XCTAssertTrue(TransportCost.crossesBorder(from: "DE", to: "UK"))
        XCTAssertFalse(TransportCost.crossesBorder(from: "UK", to: "UK"))
        XCTAssertEqual(TransportCost.mode(from: "DE", to: "FR", cargo: .standard), .road)
        XCTAssertEqual(TransportCost.mode(from: "UK", to: "AU", cargo: .standard), .sea)
        XCTAssertEqual(TransportCost.mode(from: "UK", to: "AU", cargo: .perishable), .air)
    }

    func testQuoteShape() {
        let none = TransportCost.quote(goodsValue: 0, from: "UK", to: "AU")
        XCTAssertEqual(none.fees, 0)
        let bad = TransportCost.quote(goodsValue: .nan, from: "UK", to: "AU")
        XCTAssertEqual(bad.landed, 0)
        let eu = TransportCost.quote(goodsValue: 100_000, from: "DE", to: "FR")
        XCTAssertEqual(eu.customs, 0)
        XCTAssertGreaterThan(eu.transport, 0)
        let far = TransportCost.quote(goodsValue: 100_000, from: "UK", to: "AU")
        XCTAssertGreaterThan(far.customs, 0)
        XCTAssertGreaterThan(far.transport, eu.transport)
        XCTAssertGreaterThan(far.transitWeeks, eu.transitWeeks)
        let light = TransportCost.quote(goodsValue: 100_000, from: "UK", to: "AU", cargo: .light)
        let bulky = TransportCost.quote(goodsValue: 100_000, from: "UK", to: "AU", cargo: .bulky)
        XCTAssertLessThan(light.transport, bulky.transport)
        XCTAssertEqual(far.landed, far.goodsValue + far.transport + far.customs)
    }

    func testPlayerDemandIsBounded() {
        XCTAssertEqual(PlayerDemand.factor(playerCount: PlayerDemand.referenceCount), 1, accuracy: 1e-9)
        XCTAssertEqual(PlayerDemand.factor(playerCount: 0), PlayerDemand.lowest, accuracy: 1e-9)
        XCTAssertEqual(PlayerDemand.factor(playerCount: -50), PlayerDemand.lowest, accuracy: 1e-9)
        XCTAssertEqual(PlayerDemand.factor(playerCount: Int.max), PlayerDemand.highest, accuracy: 1e-9)
        var last = 0.0
        for n in [0, 1, 10, 100, 200, 1000, 10_000, 1_000_000] {
            let f = PlayerDemand.factor(playerCount: n)
            XCTAssertGreaterThanOrEqual(f, last)
            XCTAssertTrue(f >= PlayerDemand.lowest && f <= PlayerDemand.highest)
            last = f
        }
    }

    func testAQuietCountryOnlineHasNoFewerCustomersThanOfflinePlay() {
        for n in [0, 3, 80, 120, PlayerDemand.referenceCount] { XCTAssertEqual(PlayerDemand.factor(playerCount: n), 1, accuracy: 1e-9, "\(n) players") }
        XCTAssertGreaterThan(PlayerDemand.factor(playerCount: 400), 1.1)
    }

    func testProviderDrivesDemandFactor() {
        defer { PlayerDemand.provider = nil }
        PlayerDemand.provider = nil
        XCTAssertEqual(PlayerDemand.factor(country: "UK"), 1)
        PlayerDemand.provider = ActivePlayerCounts(counts: ["UK": 5000, "NO": 3, "DE": 200])
        XCTAssertGreaterThan(PlayerDemand.factor(country: "UK"), 1.2)
        XCTAssertEqual(PlayerDemand.factor(country: "NO"), 1, accuracy: 1e-9)
        XCTAssertEqual(PlayerDemand.factor(country: "DE"), 1, accuracy: 1e-9)
    }

    func testDemandModelUsesPlayerFactor() throws {
        defer { PlayerDemand.provider = nil }
        var (e, id) = try engine(weeks: 6)
        let co = try XCTUnwrap(e.state.company(id))
        let w = World(state: e.state, data: e.data)
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        PlayerDemand.provider = nil
        let base = DemandModel.compute(co, bd, w)
        XCTAssertNil(base.part("players"))
        PlayerDemand.provider = ActivePlayerCounts(counts: [co.countryCode: 100_000])
        let boosted = DemandModel.compute(co, bd, w)
        XCTAssertEqual(try XCTUnwrap(boosted.part("players")), PlayerDemand.highest, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(boosted.customers, base.customers)
        _ = e.state
    }

    func engine(weeks: Int) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 60_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for _ in 0..<(weeks * 7) { e.nextDay() }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id)
    }

    func loss(_ e: GameEngine, _ id: Int) -> Double { e.state.company(id)?.activity.total["loss"] ?? 0 }

}
