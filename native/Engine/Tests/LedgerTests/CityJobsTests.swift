import XCTest
import GameCore
import Businesses
import Employees
import Property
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
        let game = try cafe()
        let after = refreshed(game.engine)
        let company = try XCTUnwrap(after.state.company(game.company))
        XCTAssertGreaterThanOrEqual(JobMarket.travel(company), 1)
        XCTAssertLessThanOrEqual(JobMarket.travel(company), JobMarket.travelMost)
        let heads = after.cityStaffHeads()
        XCTAssertEqual(heads.reduce(0) { $0 + $1.heads }, after.state.staff(of: company).filter { !$0.isOffSeason && !$0.isManager }.count)
        XCTAssertTrue(heads.allSatisfy { $0.companyKey == "own.\(game.company)" })
    }
}
