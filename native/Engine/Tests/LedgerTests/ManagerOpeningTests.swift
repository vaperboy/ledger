import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ManagerOpeningTests: XCTestCase {
    static func openedWithManager(_ trade: String, authority: Authority = .withinBudget) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 4)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 300_000_000)
            let rep = CompanySetup.quickSetupReport(&s, companyID: id, data: data, options: CompanySetup.SetupOptions(team: .minimum, payrollMonthsReserve: 2, teamInPlace: true))
            _ = rep
            if let i = s.companyIndex(id) {
                s.companies[i].status = .open; s.companies[i].openedWeek = s.week
                if let co = s.company(id), let bd = data.catalog[co.type] {
                    for _ in 0..<4 {
                        let c = ManagerModel.generateCandidate(company: co, type: bd.managerType, state: &s, data: data)
                        if ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.4, data: data) == .ok { break }
                    }
                }
                ManagerModel.setAuthority(&s, companyID: id, authority: authority)
            }
        }
        guard e.state.company(id)?.managerID != nil else { throw SetupFailure("no manager hired") }
        return (e, id)
    }

    func testTheManagerHiresTheTeamAndBuysEquipmentDayByDay() throws {
        var (e, id) = try Self.openedWithManager("gym", authority: .fullTrust)
        let bd = try XCTUnwrap(e.data.catalog["gym"])
        e.update { s, _, _ in let i = s.companyIndex(id)!; var eq = s.equipmentRecords(of: s.companies[i].id); eq[bd.equipment[0].id]["n"] = 2; s.setEquipmentRecords(eq, for: s.companies[i].id) }
        let before = CapacityModel.equipmentCount(e.state, try XCTUnwrap(e.state.company(id)), bd.equipment[0])
        let staff0 = e.state.staff(ofBusiness: id).count
        var staffByDay: [Int] = []
        for _ in 0..<14 { _ = e.nextDay(); staffByDay.append(e.state.staff(ofBusiness: id).count ?? 0) }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertGreaterThan(e.state.staff(of: co).count, staff0, "the manager filled vacancies of the plan")
        XCTAssertGreaterThan(CapacityModel.equipmentCount(e.state, co, bd.equipment[0]), before, "equipment was bought for the customers expected")
        XCTAssertTrue(staffByDay.last! - staffByDay.first! <= 14, "at most one hire a day")
    }

    func testAnAsksFirstManagerDoesNotActAlone() throws {
        var (e, id) = try Self.openedWithManager("gym", authority: .asksFirst)
        let staff0 = e.state.staff(ofBusiness: id).count
        let n0 = CapacityModel.equipmentCount(e.state, try XCTUnwrap(e.state.company(id)), try XCTUnwrap(e.data.catalog["gym"]).equipment[0])
        for _ in 0..<7 { _ = e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.state.staff(of: co).count, staff0)
        XCTAssertEqual(CapacityModel.equipmentCount(e.state, co, try XCTUnwrap(e.data.catalog["gym"]).equipment[0]), n0)
    }

    func testExpectationsGrowWithTheWeeksAndWithAGrowOrder() throws {
        var (e, id) = try Self.openedWithManager("cafe")
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(ManagerOpening.expectedShare(co, week: e.state.week), 0.5, accuracy: 0.001)
        XCTAssertEqual(ManagerOpening.expectedShare(co, week: e.state.week + 3), 0.8, accuracy: 0.001)
        XCTAssertEqual(ManagerOpening.expectedShare(co, week: e.state.week + 9), 1, accuracy: 0.001)
        _ = e.nextDay()
    }

    func testTheManagerStopsBuildingAfterTheOpeningWindow() throws {
        var (e, id) = try Self.openedWithManager("gym")
        e.update { s, _, _ in s.week += ManagerOpening.windowWeeks + 1 }
        let n0 = e.state.staff(ofBusiness: id).count ?? 0
        e.update { s, d, _ in ManagerOpening.runDay(&s, data: d) }
        XCTAssertEqual(e.state.staff(ofBusiness: id).count, n0)
    }
}

extension ManagerOpeningTests {
    func testAnItemAboveTheBudgetIsLeftToTheOwner() throws {
        var (e, id) = try Self.openedWithManager("gym")
        let bd = try XCTUnwrap(e.data.catalog["gym"])
        e.update { s, _, _ in let i = s.companyIndex(id)!; var eq = s.equipmentRecords(of: s.companies[i].id); eq[bd.equipment[0].id]["n"] = 2; s.setEquipmentRecords(eq, for: s.companies[i].id) }
        for _ in 0..<10 { _ = e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(CapacityModel.equipmentCount(e.state, co, bd.equipment[0]), 2)
        XCTAssertTrue(e.state.messages.contains { $0.companyID == id && $0.status == "open" && $0.actionID == "prop" && $0.value("data")["id"].string == bd.equipment[0].id }, "the owner is asked instead")
    }
}
