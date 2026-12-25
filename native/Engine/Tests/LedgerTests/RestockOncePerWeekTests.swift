import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class RestockOncePerWeekTests: XCTestCase {
    private func shopWithSuppliers() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open }
            s.appointManager(personID: 999_999, ofBusiness: id, monthlyWage: 0) }
        for row in e.supplierGoods(companyID: id) {
            if let offer = e.supplierOffers(companyID: id, good: row.good).first { _ = e.supplierChoose(companyID: id, good: row.good, sellerID: offer.sellerID) }
        }
        e.update { s, _, _ in
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) where r.detail[MarketStockDetail.quantity] != nil { _ = try? s.holdings.remove(r.ref) }
        }
        return (e, id)
    }

    private func unitsDelivered(_ e: GameEngine, _ id: Int) -> Int {
        SupplierBook.contracts(e.state, companyID: id).filter { !ServiceHelp.isService($0.good) }.reduce(0) { $0 + $1.delivered }
    }

    func testOneWeekPlacesOneRestockNotTwo() throws {
        let (base, id) = try shopWithSuppliers()
        XCTAssertFalse(SupplierBook.contracts(base.state, companyID: id).isEmpty)
        var once = base
        once.update { s, data, _ in if let i = s.companyIndex(id) { SupplierRestock.run(&s, companyIndex: i, data: data) } }
        let single = unitsDelivered(once, id)
        XCTAssertGreaterThan(single, 0)
        var week = base
        let slot = GameCalendar.slot(ofCompany: id)
        week.update { s, _, _ in s.day = slot }
        XCTAssertEqual(GoodsFlow.weeklyValue(try XCTUnwrap(week.state.company(id))), 0)
        week.runCompanyModels(day: slot)
        XCTAssertEqual(unitsDelivered(week, id), single)
    }
}
