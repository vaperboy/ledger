import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ManagerStoreTests: XCTestCase {
    private func managedCafe(seed: Int) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 90_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        let cands = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.2), .ok)
        e.hireOpeningTeam(companyID: id)
        var days = 0
        while e.state.company(id)?.status != .open, days < 300 { _ = e.nextDay(); days += 1 }
        XCTAssertEqual(e.state.company(id)?.status, .open, "the cafe should have opened")
        return (e, id)
    }

    private func ratios(_ e: GameEngine, _ id: Int) -> [Double] {
        SalesItems.rows(e.state, companyID: id, data: e.data).filter { $0.marketPrice > 0 && SalesItems.refusal(e.state, companyID: id, itemID: $0.id, data: e.data) == nil }.map { $0.price / $0.marketPrice }
    }

    private func review(_ e: inout GameEngine, _ id: Int) {
        e.update { s, d, _ in ManagerStore.pricing(&s, s.companyIndex(id)!, data: d) }
    }

    func testTheManagerDeskNeedsAManager() throws {
        let (e, id) = try managedCafe(seed: 5)
        XCTAssertNotNil(e.managerDesk(companyID: id))
        var none = e
        none.update { s, _, _ in s.clearManager(ofBusiness: s.companies[s.companyIndex(id)!].id) }
        XCTAssertNil(none.managerDesk(companyID: id))
    }

    func testTheDirectionIsSetAndReadBack() throws {
        var (e, id) = try managedCafe(seed: 5)
        XCTAssertNil(try XCTUnwrap(e.managerDesk(companyID: id)).direction)
        e.setDirection(companyID: id, direction: .quality)
        XCTAssertEqual(ManagerModel.direction(of: try XCTUnwrap(e.state.company(id))), .quality)
        XCTAssertEqual(try XCTUnwrap(e.managerDesk(companyID: id)).direction, .quality)
        e.setDirection(companyID: id, direction: nil)
        XCTAssertNil(ManagerModel.direction(of: try XCTUnwrap(e.state.company(id))))
        XCTAssertTrue(ManagerModel.Direction.grow.marketingShare > ManagerModel.Direction.quality.marketingShare)
        XCTAssertTrue(ManagerModel.Direction.lean.marketingShare > ManagerModel.Direction.cash.marketingShare)
        XCTAssertEqual(ManagerModel.Direction.allCases.map(\.priceSteps), [-1, 0, 1, 1])
    }

    func testPricesMoveOneStepAtATimeInsideTheBandTheDirectionPicks() throws {
        var (e, id) = try managedCafe(seed: 6)
        XCTAssertFalse(ratios(e, id).isEmpty)
        e.setDirection(companyID: id, direction: .grow)
        review(&e, id)
        XCTAssertTrue(ratios(e, id).allSatisfy { abs($0 - 0.95) < 1e-6 }, "grow: one step under the market")
        review(&e, id)
        XCTAssertTrue(ratios(e, id).allSatisfy { abs($0 - 0.95) < 1e-6 }, "the band's edge holds")
        e.setDirection(companyID: id, direction: .quality)
        review(&e, id)
        XCTAssertTrue(ratios(e, id).allSatisfy { abs($0 - 1.0) < 1e-6 })
        review(&e, id)
        XCTAssertTrue(ratios(e, id).allSatisfy { abs($0 - 1.05) < 1e-6 }, "quality: one step over")
        e.setDirection(companyID: id, direction: .lean)
        review(&e, id)
        XCTAssertTrue(ratios(e, id).allSatisfy { abs($0 - 1.0) < 1e-6 }, "lean holds the market price")
        XCTAssertFalse(ManagerModel.actions(try XCTUnwrap(e.state.company(id))).isEmpty, "the move is in the manager's report")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAManagerRestocksFromTheMarketOnlyWithinTheBudget() throws {
        func spent(_ budget: Authority) throws -> Double {
            var (e, id) = try managedCafe(seed: 7)
            e.setManagerAuthority(companyID: id, authority: budget)
            e.update { s, _, _ in
                let co = s.company(id)!
                for weight in GoodsFlow.plan(co)?.weights ?? [] {
                    _ = s.takeMarketStock(owner: s.playerOwner, good: weight.good, quantity: s.marketStock(of: s.playerOwner, good: weight.good, countryCode: co.countryCode), countryCode: co.countryCode)
                }
            }
            let before = e.state.cash
            e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(id)!, data: d) }
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
            return before - e.state.cash
        }
        let tight = try spent(.asksFirst), free = try spent(.fullTrust)
        XCTAssertGreaterThan(free, 0, "a free budget restocks")
        XCTAssertLessThanOrEqual(tight, free)
    }

    func testOpenHireProposalsOfAnOldSaveAreClosedAndSeasonalOnesToo() throws {
        var (e, id) = try managedCafe(seed: 8)
        e.update { s, _, _ in
            for (act, t) in [("prop", "hire"), ("prop", "seas"), ("mprop", "hire"), ("prop", "eq")] {
                s.addMessage(kind: "ask", from: "M", title: t, body: "", companyID: id, tone: "n", status: "open", options: [.option("Approve")], action: act,
                             data: .object(["t": .string(t), "role": "barista", "cost": 1, "id": ""]), expiresWeek: s.week + 3)
            }
            Authority.migrate(&s)
        }
        let open = e.state.messages.filter { $0.companyID == id && $0.from == "M" && $0.status == "open" }.map { $0.title }
        XCTAssertEqual(open, ["eq"], "only the equipment question is still open")
    }
}
