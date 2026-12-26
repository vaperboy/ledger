import XCTest
import GameCore
import Finance
import Countries
@testable import Businesses
@testable import Simulation

final class CompanyPageRulesTests: XCTestCase {
    private func shop() throws -> (GameEngine, Int) {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.companies.first { $0.status == .open && e.state.premises(ofBusiness: $0.id).isRented })
        return (e, co.id)
    }

    private func staffedShop() throws -> (GameEngine, Int) {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.companies.first { $0.status == .open && !e.state.staff(of: $0).isEmpty })
        return (e, co.id)
    }

    func testAClosedWeekCostsRegulars() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].awareness = 60 } }
        let quote = try XCTUnwrap(e.closureQuote(companyID: id, weeks: 2, giveUpRent: false))
        XCTAssertEqual(quote.regularsLost, 1 - 0.98 * 0.98, accuracy: 0.001)
        XCTAssertGreaterThan(try XCTUnwrap(e.closureQuote(companyID: id, weeks: 8, giveUpRent: false)).regularsLost, quote.regularsLost)
        XCTAssertEqual(e.state.company(id)?.awareness, 60)
    }

    func testRegularsComeBackAfterReopening() throws {
        let (e, id) = try shop()
        var s = e.state
        let i = try XCTUnwrap(s.companyIndex(id))
        let bd = try XCTUnwrap(e.data.catalog[s.companies[i].type])
        s.companies[i].awareness = 60
        for _ in 0..<2 { Satisfaction.regularsDrift(&s, i, bd, e.data.balance.closure) }
        let low = s.companies[i].awareness
        XCTAssertEqual(low, 60 * 0.98 * 0.98, accuracy: 0.001)
        for _ in 0..<20 { Satisfaction.regularsReturn(&s, i, e.data.balance.closure) }
        XCTAssertEqual(s.companies[i].awareness, 60, accuracy: 0.001)
        XCTAssertEqual(s.companies[i].num(Satisfaction.regularsAwayKey), 0, accuracy: 0.001)
    }

    func testRegularsNeverFallBelowTheFloor() throws {
        let (e, id) = try shop()
        var s = e.state
        let i = try XCTUnwrap(s.companyIndex(id))
        let bd = try XCTUnwrap(e.data.catalog[s.companies[i].type])
        s.companies[i].awareness = 40
        for _ in 0..<500 { Satisfaction.regularsDrift(&s, i, bd, e.data.balance.closure) }
        XCTAssertEqual(s.companies[i].awareness, e.data.balance.closure.regularsFloor, accuracy: 0.001)
    }

    func testAShortClosureHurtsLessThanALossMakingDeadSeason() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].awareness = 60
            PriceMoves.addModifier(&s, i, key: "dem", multiplier: 0.05, weeks: 8)
        }
        var open = e
        var shut = e
        XCTAssertEqual(shut.closeCompany(companyID: id, weeks: 2, giveUpRent: false), .ok)
        for _ in 0..<14 { _ = open.nextDay(); _ = shut.nextDay() }
        let before: Double = e.state.company(id)?.activity.totals.profit(.year) ?? 0
        let lostShut: Double = (shut.state.company(id)?.activity.totals.profit(.year) ?? 0) - before
        let lostOpen: Double = (open.state.company(id)?.activity.totals.profit(.year) ?? 0) - before
        XCTAssertLessThan(lostOpen, 0)
        XCTAssertGreaterThan(lostShut, lostOpen)
    }

    func testOpeningNeedsTheTeamAndTheFirstStock() throws {
        var (e, id) = try CompanyPageReadsTests.founded(size: 1)
        let ids = e.openingChecklist(companyID: id).map { $0.id }
        XCTAssertTrue(ids.contains("team"))
        XCTAssertTrue(ids.contains("stock"))
        XCTAssertFalse(ids.contains("stockcash"))
        XCTAssertEqual(e.openingChecklist(companyID: id).first { $0.id == "team" }?.isDone, false)
        XCTAssertEqual(e.openCompany(companyID: id), .missing)
        _ = e.quickSetup(companyID: id)
        let done = e.openingChecklist(companyID: id)
        XCTAssertEqual(done.first { $0.id == "team" }?.isDone, true)
        XCTAssertEqual(done.first { $0.id == "stock" }?.isDone, true)
        XCTAssertFalse(e.orderOpeningStock(companyID: id))
    }

    func testOrderingTheFirstStockTicksTheStep() throws {
        var (e, id) = try CompanyPageReadsTests.founded()
        XCTAssertTrue(e.orderOpeningStock(companyID: id))
        XCTAssertEqual(e.openingChecklist(companyID: id).first { $0.id == "stock" }?.isDone, true)
    }

    func testACompanyAlreadyInSetupInAnOldSaveOpensAsBefore() throws {
        var (e, id) = try CompanyPageReadsTests.founded()
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            var flags: [String: JSONValue] = s.companies[i].value(CompanyKey.flags).object
            flags["steps2"] = nil
            s.companies[i].set(CompanyKey.flags, .object(flags))
            _ = CompanySetup.quickSetupReport(&s, companyID: id, data: data, options: CompanySetup.SetupOptions(teamInPlace: true))
        }
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var docs = s.companies[i].value(CompanyKey.documents)
            for key in docs.object.keys { docs[key]["st"] = "ok" }
            s.companies[i].set(CompanyKey.documents, docs)
        }
        XCTAssertTrue(e.state.staff(of: try XCTUnwrap(e.state.company(id))).isEmpty)
        XCTAssertEqual(e.openingChecklist(companyID: id).filter { !$0.isDone }.map { $0.id }, [])
        XCTAssertEqual(e.openCompany(companyID: id), .ok)
        XCTAssertGreaterThan(e.state.company(id)?.inventory ?? 0, 0)
    }

    func testAPromisedTeamCannotBeClosedDownForGood() throws {
        var (e, id) = try staffedShop()
        e.update { s, _, _ in Dismissal.promiseTeam(&s, companyID: id) }
        XCTAssertNotNil(e.windUpRefusal(companyID: id))
        XCTAssertFalse(e.windUpCompany(companyID: id))
        XCTAssertEqual(e.state.company(id)?.status, .open)
        e.update { s, _, _ in s.week += 13 }
        XCTAssertNil(e.windUpRefusal(companyID: id))
        XCTAssertTrue(e.windUpCompany(companyID: id))
    }

    func testABuyerCannotLayOffTheTeamForNinetyDays() throws {
        var (e, id) = try staffedShop()
        e.update { s, _, _ in Dismissal.promiseTeam(&s, companyID: id) }
        let co = try XCTUnwrap(e.state.company(id))
        let member = try XCTUnwrap(e.state.staff(of: co).first)
        XCTAssertEqual(e.teamPromiseDays(personID: member.id), Dismissal.teamPromiseLength)
        XCTAssertNotNil(e.teamPromiseRefusal(personID: member.id))
        var s = e.state
        XCTAssertNil(Dismissal.dismiss(&s, companyID: id, staffID: member.id, reason: .redundancy, data: e.data))
        XCTAssertNil(Dismissal.dismiss(&s, companyID: id, staffID: member.id, reason: .unjustified, data: e.data))
        var quit = s
        XCTAssertNotNil(Dismissal.dismiss(&quit, companyID: id, staffID: member.id, reason: .resignation, data: e.data))
        var cause = s
        XCTAssertNotNil(Dismissal.dismiss(&cause, companyID: id, staffID: member.id, reason: .forCause, data: e.data))
        s.week += 13
        XCTAssertNil(Dismissal.promiseRefusal(s, personID: member.id))
        XCTAssertNotNil(Dismissal.dismiss(&s, companyID: id, staffID: member.id, reason: .redundancy, data: e.data))
    }
}
