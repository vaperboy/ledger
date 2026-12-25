import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ManagementPagesTests: XCTestCase {
    private func managedCafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 90_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        let cands = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.2), .ok)
        e.hireOpeningTeam(companyID: id)
        var days = 0
        while e.state.company(id)?.status != .open, days < 300 { _ = e.nextDay(); days += 1 }
        XCTAssertEqual(e.state.company(id)?.status, .open)
        return (e, id)
    }

    private func wear(_ e: inout GameEngine, _ id: Int, to c: Double) {
        e.update { s, _, _ in
            let company = s.companies[s.companyIndex(id)!].id
            var units = s.equipmentUnits(of: company).object
            for (key, list) in units {
                units[key] = .array(list.array.map { u in
                    var v = u
                    v["tc"] = .number(c); v["vis"] = .number(c); v["c0"] = .number(c); v["down"] = 0
                    return v
                })
            }
            s.setEquipmentUnits(.object(units), for: company)
        }
    }

    private func work(_ e: inout GameEngine, _ id: Int) {
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            ManagerModel.serviceWork(&s, i, d.catalog[s.companies[i].type]!, data: d)
        }
    }

    private func services(_ e: GameEngine, _ id: Int) -> [ManagerAction] {
        ManagerModel.actions(e.state.company(id)!).filter { $0.kind == "service" }
    }

    func testAManagerOrdersNoServiceUntilTheSwitchIsOn() throws {
        var (e, id) = try managedCafe()
        e.setManagerAuthority(companyID: id, authority: .fullTrust)
        wear(&e, id, to: 0.3)
        XCTAssertFalse(e.managerOrdersServices(companyID: id))
        work(&e, id)
        XCTAssertTrue(services(e, id).isEmpty)
        e.setManagerOrdersServices(companyID: id, on: true)
        XCTAssertTrue(e.managerOrdersServices(companyID: id))
        let cash = e.state.cash
        work(&e, id)
        let done = services(e, id)
        XCTAssertFalse(done.isEmpty)
        XCTAssertEqual(cash - e.state.cash, done.reduce(0) { $0 + $1.amount }, accuracy: 0.01)
    }

    func testSoundMachinesAreLeftAlone() throws {
        var (e, id) = try managedCafe()
        e.setManagerAuthority(companyID: id, authority: .fullTrust)
        e.setManagerOrdersServices(companyID: id, on: true)
        wear(&e, id, to: 0.9)
        work(&e, id)
        XCTAssertTrue(services(e, id).isEmpty)
    }

    func testActionsKeepTheirWeeklyMoneyAndOldOnesReadAsNone() throws {
        var (e, id) = try managedCafe()
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s.companies[i].set(ManagerModel.actionsKey, .array([.object(["w": 1, "k": "ads", "t": "Old", "a": 0, "r": ""])]))
            ManagerModel.recordAction(&s, companyIndex: i, kind: "ads", title: "Cut", weekly: 40, reason: "")
        }
        XCTAssertEqual(ManagerModel.actions(try XCTUnwrap(e.state.company(id))).map(\.weekly), [0, 40])
    }

    func testTheNextServiceComesFromTheWear() {
        XCTAssertEqual(EquipmentMarket.weeksUntilCare(condition: 0.72, reliability: 1, utilisation: 0.6), 100)
        XCTAssertEqual(EquipmentMarket.weeksUntilCare(condition: 0.4, reliability: 1, utilisation: 0.6), 0)
        XCTAssertLessThan(EquipmentMarket.weeksUntilCare(condition: 0.9, reliability: 2, utilisation: 1),
                          EquipmentMarket.weeksUntilCare(condition: 0.9, reliability: 1, utilisation: 0.5))
    }

    func testAGoodsPriceChangeNeedsAnEarlierWeek() throws {
        var (e, id) = try managedCafe()
        let good = try XCTUnwrap(e.supplierGoods(companyID: id).map(\.good).first { GoodsMarket.priceClass(of: $0) != nil })
        let code = try XCTUnwrap(e.state.company(id)).countryCode
        e.update { s, _, _ in GoodsMarket.change(&s, good, code) { $0 = [:] } }
        XCTAssertNil(e.goodWeeklyChange(good, companyID: id))
        e.update { s, _, _ in GoodsMarket.change(&s, good, code) { $0["p"] = 1.1; $0["h"] = .array([1]) } }
        XCTAssertEqual(try XCTUnwrap(e.goodWeeklyChange(good, companyID: id)), 0.1, accuracy: 0.001)
    }
}
