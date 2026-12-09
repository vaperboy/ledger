import XCTest
import GameCore
import Countries
import Employees
import Finance
import Businesses
@testable import Simulation

final class CompanyCountryRulesTests: XCTestCase {
    private func abroad() throws -> (GameEngine, Int, String) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 11)
        let other = "DE"
        var made = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            let city = data.countries[other]!.cities[0].id
            if case .success(let id) = CompanySetup.create(&s, tradeID: "cafe", cityID: city, size: 1, name: "Abroad Cafe", countryCode: other, data: data, context: ctx) { made = id }
        }
        if made == 0 { throw SetupFailure("no foreign cafe") }
        return (e, made, other)
    }

    func testRulesComeFromCompanyCountryNotHome() throws {
        let (e, id, code) = try abroad()
        let w = World(state: e.state, data: e.data)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(w.country(co).code, code)
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        XCTAssertEqual(Vat.rate(co, bd, w), 0)
    }

    func testBusinessAbroadIsTaxedAtHomeRates() throws {
        var (e, _, code) = try abroad()
        e.update { s, data, ctx in
            s.books.add("rev", 1_000_000)
            let home = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode)
            XCTAssertNotEqual(code, s.homeCountryCode)
            XCTAssertEqual(ProfitTax.assess(s, context: ctx).tax, 1_000_000 * home.profitTax, accuracy: 1)
        }
    }

    func testSeveranceUsesCompanyCountrySocial() throws {
        var (e, id, _) = try abroad()
        var sev = 0.0, social = 0.0, wage = 0.0
        e.update { s, data, _ in
            let i = s.companyIndex(id)!
            var m = StaffMember(raw: [:])
            m.id = s.makeID(); m.role = "waiter"; m.monthlyWage = 300_000; m.hiredWeek = s.week - 60
            s.companies[i].staff.append(m)
            wage = m.monthlyWage
            social = World(state: s, data: data).country(s.companies[i]).employerOnCost(monthlyWage: 300_000)
            sev = Dismissal.dismiss(&s, companyID: id, staffID: m.id, reason: .redundancy, data: data)?.paid ?? 0
        }
        let weeks = LabourRules(code: "DE").termination(tenureWeeks: 60).weeks
        XCTAssertGreaterThan(weeks, 0)
        XCTAssertEqual(sev, wage * 12 / 52 * weeks * (1 + social), accuracy: 1)
    }
}
