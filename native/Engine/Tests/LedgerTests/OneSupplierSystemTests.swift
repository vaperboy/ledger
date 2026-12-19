import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class OneSupplierSystemTests: XCTestCase {
    private func levelOneCafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds") }
        XCTAssertEqual(LevelCurve.level(e.state), 1)
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id)
    }

    func testALevelOneBusinessRestocksThroughASupplierContract() throws {
        var (e, id) = try levelOneCafe()
        e.update { s, _, _ in
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) where r.detail[MarketStockDetail.quantity] != nil { _ = try? s.holdings.remove(r.ref) }
        }
        for _ in 0..<14 { e.nextDay() }
        let contracts = SupplierBook.contracts(e.state, companyID: id)
        XCTAssertFalse(contracts.isEmpty)
        XCTAssertGreaterThan(contracts.reduce(0) { $0 + $1.delivered }, 0)
    }

    func testANewBusinessHasASupplierContractForEveryGoodItBuysFromTheDayItOpens() throws {
        let (e, id) = try levelOneCafe()
        let goods = e.supplierGoods(companyID: id)
        XCTAssertFalse(goods.isEmpty)
        for row in goods where !e.supplierOffers(companyID: id, good: row.good).isEmpty { XCTAssertFalse(row.contracts.isEmpty, row.name) }
    }
}
