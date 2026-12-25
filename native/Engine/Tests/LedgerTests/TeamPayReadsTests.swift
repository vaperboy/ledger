import XCTest
import GameCore
import Countries
import Employees
@testable import Businesses
@testable import Simulation

final class TeamPayReadsTests: XCTestCase {
    func testNoCityAverageIsBelowTheLeastPay() throws {
        let data = try GameData.bundled()
        let e = try GameEngine.showcase(wealthy: false)
        let world = World(state: e.state, data: data)
        for co in e.state.liveCompanies {
            let floor = world.minimumWage(co)
            for role in data.catalog.tables.roles.keys {
                XCTAssertGreaterThanOrEqual(e.goingRate(for: .worker(role: role), companyID: co.id), floor, "\(role) in \(co.countryCode)")
            }
            XCTAssertGreaterThanOrEqual(e.goingRate(for: .manager, companyID: co.id), floor)
            XCTAssertGreaterThanOrEqual(e.goingRate(for: .assistant, companyID: co.id), floor)
        }
        for country in data.countries.countries {
            var s = e.state
            s.homeCountryCode = country.code
            let floor = Wages.leastPay(country: country, state: s, rates: world.rates)
            for role in data.catalog.tables.roles.keys {
                XCTAssertGreaterThanOrEqual(Wages.market(role: role, company: nil, state: s, data: data), floor, "\(role) in \(country.code)")
            }
        }
    }

    func testTheTeamCostAddsUp() throws {
        let e = try GameEngine.showcase(wealthy: false)
        for co in e.state.liveCompanies where co.status == .open {
            let cost = try XCTUnwrap(e.teamCost(companyID: co.id))
            let lines = e.payLines(companyID: co.id)
            XCTAssertEqual(cost.pay, lines.reduce(0) { $0 + $1.pay }, accuracy: 0.5)
            XCTAssertEqual(cost.pay + cost.taxAndInsurance + cost.other, cost.total, accuracy: 0.5)
            XCTAssertEqual(cost.hours, lines.reduce(0) { $0 + $1.hours }, accuracy: 0.001)
        }
    }

    func testTheFurthestBelowTheCityIsPicked() {
        func line(_ id: Int, _ pay: Double) -> PayLine { PayLine(id: id, isManager: false, role: "cook", pay: pay, hours: 37.5, cityPay: 100) }
        XCTAssertEqual(line(1, 94).percentFromCity, -6)
        XCTAssertEqual(PayLine.furthestBelow([line(1, 103), line(2, 94), line(3, 97)])?.id, 2)
        XCTAssertNil(PayLine.furthestBelow([line(1, 100), line(2, 101)]))
    }

    func testFindingFeeAndTheUsualNumber() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.liveCompanies.first { c in e.staffingPlan(companyID: c.id).contains { !$0.seasonal && $0.role != StaffingPlan.managerRole } })
        let row = try XCTUnwrap(e.staffingPlan(companyID: co.id).first { !$0.seasonal && $0.role != StaffingPlan.managerRole })
        XCTAssertEqual(e.findingFee(companyID: co.id, role: row.role), (e.goingRate(for: .worker(role: row.role), companyID: co.id) * 0.4).rounded(), accuracy: 1)
        let usual = e.usualHeadcount(companyID: co.id, role: row.role)
        XCTAssertTrue(e.setHeadcountTarget(companyID: co.id, role: row.role, target: usual + 2))
        XCTAssertEqual(e.usualHeadcount(companyID: co.id, role: row.role), usual)
    }

    func testTheLowestPayIsNeverAboveTheRest() throws {
        let e = try GameEngine.showcase(wealthy: false)
        for co in e.state.liveCompanies where co.status == .open {
            let check = e.leastPayCheck(companyID: co.id)
            XCTAssertEqual(check.lowest?.pay, e.payLines(companyID: co.id).map(\.pay).filter { $0 > 0 }.min())
            if let desks = e.deskUse(companyID: co.id) { XCTAssertEqual(desks.free, max(0, desks.capacity - desks.personIDs.count - (desks.youSit ? 1 : 0))) }
        }
    }
}
