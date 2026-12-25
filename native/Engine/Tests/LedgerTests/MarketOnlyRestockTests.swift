import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class MarketOnlyRestockTests: XCTestCase {
    private static func keepAManager(_ s: inout GameState, _ id: Int, _ data: GameData) {
        guard let co = s.company(id), co.status == .open, co.managerID == nil, let bd = data.catalog[co.type] else { return }
        for _ in 0..<4 {
            let c = ManagerModel.generateCandidate(company: co, type: bd.managerType, state: &s, data: data)
            if ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.4, data: data) == .ok { return }
        }
    }

    func testACafeABakeryAndAFactoryRestockOnlyFromSupplierContractsOnTheMarketForTwoYears() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        var ids: [String: Int] = [:]
        for trade in ["cafe", "bakery", "factory"] {
            let id = ScenarioTests.start(&e, trade)
            guard e.state.company(id) != nil else { throw SetupFailure("no \(trade)") }
            _ = e.openCompany(companyID: id)
            e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
            ids[trade] = id
        }
        var shortWeeks: [String: Int] = [:]
        var soldOutWeeks: [String: Int] = [:]
        for week in 0..<104 {
            e.update { s, data, _ in for id in ids.values { Self.keepAManager(&s, id, data) } }
            for id in ids.values { _ = e.supplierPickCheapest(companyID: id) }
            e.update { s, data, _ in
                guard let id = ids["factory"], let co = s.company(id) else { return }
                let short = 4 - s.staff(ofBusiness: id).filter { $0.role == "operator" }.count
                if co.status == .open && short > 0 { _ = CompanySetup.hireTeam(&s, companyID: id, needs: [(role: "operator", count: short)], data: data) }
            }
            for _ in 0..<7 {
                e.update { s, _, _ in for id in ids.values { OwnerAttention.stamp(&s, companyID: id) } }
                e.orderWhatIsShort()
                _ = e.nextDay()
                for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
            }
            if week >= 3 {
                for (trade, id) in ids {
                    guard let co = e.state.company(id), co.status == .open else { continue }
                    if GoodsFlow.lastFill(co) < 0.9 { shortWeeks[trade, default: 0] += 1 }
                    if co.lastWeek.revenue <= 0 { soldOutWeeks[trade, default: 0] += 1 }
                }
            }
            if week % 26 == 25 { XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "week \(week): \(Ledger.gaps(e.state))") }
        }
        for (trade, id) in ids {
            let co = try XCTUnwrap(e.state.company(id))
            XCTAssertEqual(co.status, .open, trade)
            XCTAssertLessThanOrEqual(shortWeeks[trade, default: 0], 3, "\(trade) ran short of goods in \(shortWeeks[trade, default: 0]) weeks")
            XCTAssertEqual(soldOutWeeks[trade, default: 0], 0, "\(trade) had weeks without any sale")
        }
        let contracts = ids.values.flatMap { SupplierBook.contracts(e.state, companyID: $0) }
        XCTAssertFalse(contracts.isEmpty)
        XCTAssertTrue(contracts.allSatisfy { !$0.isOwn && $0.delivered > 0 && $0.spent > 0 }, "the goods and the help came through supplier contracts: \(contracts)")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }
}
