import XCTest
import GameCore
import Businesses
import Employees
import Property
import Finance
@testable import Simulation

final class CityJobsTests: XCTestCase {
    private func cafe() throws -> (engine: GameEngine, company: Int, town: String) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let company = try XCTUnwrap(e.state.company(id))
        return (e, id, JobMarket.townKey(company))
    }

    private func wage(_ e: GameEngine, _ id: Int, _ role: String) -> Double {
        Wages.market(role: role, company: e.state.company(id), state: e.state, data: e.data)
    }

    private func refreshed(_ engine: GameEngine) -> GameEngine {
        var out = engine
        out.update { s, d, _ in s.refreshCityFootfall(companies: Array(s.companies.indices), data: d, engine: engine) }
        return out
    }

    func testAScarceRoleGetsDearerOnlyInThatTownAndNeverPastTheLimit() throws {
        let game = try cafe()
        var e = game.engine
        let before = wage(e, game.company, "barista")
        e.rememberCityJobMarket(game.town, factors: ["barista": 1.1])
        XCTAssertEqual(wage(e, game.company, "barista"), before * 1.1, accuracy: 100)
        XCTAssertEqual(wage(e, game.company, "chef"), wage(game.engine, game.company, "chef"))
        e.rememberCityJobMarket(game.town, factors: ["barista": 9])
        XCTAssertLessThanOrEqual(wage(e, game.company, "barista"), before * JobMarket.wageMost + 100)
        e.rememberCityJobMarket(game.town, factors: [:])
        e.rememberCityJobMarket("NO.elsewhere", factors: ["barista": 1.2])
        XCTAssertEqual(wage(e, game.company, "barista"), before)
    }

    func testTheWageRiseFromPricesAndDemandIsItsOwnFigure() throws {
        var (e, company, _) = try cafe()
        e.update { s, _, _ in s.economy.inflationIndex = 1.02 }
        let read = try XCTUnwrap(e.cityJobRole(companyID: company, role: "barista"))
        let country = try XCTUnwrap(e.state.company(company)).countryCode
        let rise = Wages.pricesAndDemand(country: country, state: e.state)
        XCTAssertEqual(read.pricesPercent, Int(((rise - 1) * 100).rounded()))
        XCTAssertGreaterThanOrEqual(read.pricesPercent, 2)
        XCTAssertEqual(read.percent, 0)
    }

    func testATramStopAndAParkBringMoreCustomers() throws {
        let game = try cafe()
        let plain = refreshed(game.engine)
        let record = try XCTUnwrap(plain.state.premisesRecord(ofBusiness: game.company))
        let place = try XCTUnwrap(plain.state.cityPlaceID(of: record.ref))
        var built = game.engine
        built.rememberCityAdditions(game.town, additions: [CityAddition(id: 1, placeID: place, kind: "tram"), CityAddition(id: 2, placeID: place, kind: "park")])
        XCTAssertEqual(built.cityAdditions(game.town).count, 2)
        let after = refreshed(built)
        let was = try XCTUnwrap(plain.state.company(game.company)).value(CompanyKey.cityFootfall).double
        let now = try XCTUnwrap(after.state.company(game.company)).value(CompanyKey.cityFootfall).double
        XCTAssertGreaterThan(now, was)
    }

    func testTravelStaysWithinItsLimitAndStaffAreCounted() throws {
        XCTAssertLessThan(CityStaffHomes.minutes(distance: 100_000, tramStop: true), CityStaffHomes.minutes(distance: 100_000))
        let game = try cafe()
        let after = refreshed(game.engine)
        let company = try XCTUnwrap(after.state.company(game.company))
        let heads = after.cityStaffHeads()
        XCTAssertEqual(heads.reduce(0) { $0 + $1.heads }, after.state.staff(of: company).filter { !$0.isOffSeason && !$0.isManager }.count)
        XCTAssertTrue(heads.allSatisfy { $0.companyKey == "own.\(game.company)" })
    }

    func testTheSmallShopTaxTakesItsShareOfProfitAndNothingFromALoss() throws {
        let game = try cafe()
        var e = game.engine
        e.rememberCityShopTax(game.town, permille: 30)
        XCTAssertEqual(e.cityShopPermille(game.town), 30)
        let company = try XCTUnwrap(e.state.company(game.company))
        guard e.state.smallShopTown(company, data: e.data) != nil else { return }
        let index = try XCTUnwrap(e.state.companyIndex(game.company))
        let now = company.activity.total
        var earned = now
        earned["rev", default: 0] -= 100_000
        var charged = e.state
        charged.chargeCityShopTax(companyIndex: index, before: earned, data: e.data)
        XCTAssertEqual(TaxBills.owed(charged) - TaxBills.owed(e.state), 3_000, accuracy: 1)
        XCTAssertEqual(charged.cash, e.state.cash)
        var told = e
        told.update { s, data, _ in s.chargeCityShopTax(companyIndex: index, before: earned, data: data) }
        XCTAssertEqual(told.cityShopTaxPayments(), [CityShopTaxPayment(companyID: game.company, town: game.town, amount: 3_000)])
        var lost = now
        lost["rev", default: 0] += 100_000
        var spared = e.state
        spared.chargeCityShopTax(companyIndex: index, before: lost, data: e.data)
        XCTAssertEqual(TaxBills.owed(spared), TaxBills.owed(e.state))
    }
}
