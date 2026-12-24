import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class ManagerGainTests: XCTestCase {
    private func shop() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 28)
        return (e, id)
    }

    func testAnOldActionHasNoEstimate() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in if let i = s.companyIndex(id) { ManagerModel.recordAction(&s, companyIndex: i, kind: "ads", title: "Old", reason: "x") } }
        XCTAssertNil(try XCTUnwrap(ManagerModel.actions(try XCTUnwrap(e.state.company(id))).last).weeklyGain)
    }

    func testDoingNothingIsWorthNothing() throws {
        let (e, id) = try shop()
        XCTAssertEqual(try XCTUnwrap(WeekEstimate.gain(from: e.state, to: e.state, companyID: id, data: e.data)), 0, accuracy: 1e-9)
    }

    func testAServiceIsWorthTheRepairItAvoids() throws {
        var (e, id) = try shop()
        let owned = try XCTUnwrap(EquipmentMarket.owned(e.state, companyID: id, data: e.data).first { !$0.units.isEmpty && $0.serviceCost > 0 })
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            var units = s.equipmentUnits(of: id)
            var list = units[owned.equipmentID].array
            for k in list.indices { list[k]["tc"] = 0.3; list[k]["warr"] = 0; list[k]["down"] = 0 }
            units[owned.equipmentID] = .array(list)
            s.setEquipmentUnits(units, for: id)
            EquipmentUnits.syncCondition(&s, companyIndex: i, equipmentID: owned.equipmentID)
            ManagerModel.setOrdersServices(&s, companyID: id, on: true)
            ManagerModel.setAuthority(&s, companyID: id, authority: .fullTrust)
        }
        let avoided = WeekEstimate.repairsAvoided(e.state, companyID: id, equipmentID: owned.equipmentID, data: e.data)
        XCTAssertGreaterThan(avoided, 0)
        let before = e.state
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog[s.companies[i].type] else { return }
            ManagerModel.serviceWork(&s, i, bd, data: d)
        }
        let action = try XCTUnwrap(ManagerModel.actions(try XCTUnwrap(e.state.company(id))).last { $0.kind == "service" })
        XCTAssertGreaterThan(try XCTUnwrap(action.weeklyGain), 0)
        XCTAssertGreaterThan(try XCTUnwrap(WeekEstimate.gain(from: before, to: e.state, companyID: id, data: e.data)), -1)
    }

    func testAPriceStepIsJudgedByTheSameDemandRule() throws {
        let (start, id) = try shop()
        for factor in [0.6, 1.5] {
            var changed = start, kept = start
            for item in start.salesItems(companyID: id) { _ = changed.setItemPrice(companyID: id, itemID: item.id, price: item.marketPrice * factor) }
            let gain = try XCTUnwrap(WeekEstimate.gain(from: kept.state, to: changed.state, companyID: id, data: start.data))
            ScenarioTests.play(&changed, days: 7 * 8)
            ScenarioTests.play(&kept, days: 7 * 8)
            let real = (changed.state.cash - kept.state.cash) / 8
            print("PRICE \(factor) estimate=\(Int(gain)) real=\(Int(real))")
            XCTAssertEqual(gain > 0, real > 0, "\(factor) \(gain) \(real)")
        }
    }
}
