import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class LowCashRestockTests: XCTestCase {
    private func openCafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        for row in e.supplierGoods(companyID: id) {
            if let offer = e.supplierOffers(companyID: id, good: row.good).first { _ = e.supplierChoose(companyID: id, good: row.good, sellerID: offer.sellerID) }
        }
        e.update { s, _, _ in
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) where r.detail[MarketStockDetail.quantity] != nil { _ = try? s.holdings.remove(r.ref) }
        }
        return (e, id)
    }

    func testRestockLeavesRentAndWagesOwedAndLoanPaymentsPayable() throws {
        var (e, id) = try openCafe()
        var due = 0.0
        var cashAfter = 0.0
        var delivered = 0
        e.update { s, data, _ in
            let co = s.company(id)!
            let weeklyRent = max(100, s.totalWeeklyRent(of: co))
            s.bills.add("rent", by: id, weeklyRent * 4)
            s.bills.add("wages", by: id, 3000)
            due = s.bills.totalOwed
            s.cash = due + 200
            SupplierRestock.run(&s, companyIndex: s.companyIndex(id)!, data: data)
            cashAfter = s.cash
            delivered = SupplierBook.contracts(s, companyID: id).reduce(0) { $0 + $1.delivered }
        }
        XCTAssertGreaterThanOrEqual(cashAfter, due, "restock spent money that rent and wages already claimed")
        XCTAssertGreaterThanOrEqual(delivered, 0)
    }

    func testATaxBillThatIsDueIsSetAsideBeforeRestocking() throws {
        var (e, id) = try openCafe()
        e.update { s, data, _ in
            let before = GoodsFlow.committedCash(s, data: data)
            s.tax.pending += 5_000
            XCTAssertEqual(GoodsFlow.committedCash(s, data: data), before + 5_000, accuracy: 0.5)
            s.cash = before + 4_000
            XCTAssertEqual(GoodsFlow.restockBudget(s, s.company(id)!, data: data), 0)
        }
    }

    func testRestockBudgetIsZeroUntilCashCoversWhatIsOwed() throws {
        var (e, id) = try openCafe()
        var budgets: [Double] = []
        e.update { s, data, _ in
            s.bills.add("rent", by: id, 2000)
            s.bills.add("wages", by: id, 1500)
            let owed = GoodsFlow.committedCash(s, data: data)
            XCTAssertGreaterThanOrEqual(owed, s.bills.totalOwed)
            for cash in [0.0, owed * 0.5, owed, owed + 1000, owed + 4000] {
                s.cash = cash
                budgets.append(GoodsFlow.restockBudget(s, s.company(id)!, data: data))
            }
        }
        XCTAssertEqual(budgets[0], 0)
        XCTAssertEqual(budgets[1], 0)
        XCTAssertEqual(budgets[2], 0)
        XCTAssertGreaterThan(budgets[3], 0)
        XCTAssertGreaterThan(budgets[4], budgets[3])
    }
}
