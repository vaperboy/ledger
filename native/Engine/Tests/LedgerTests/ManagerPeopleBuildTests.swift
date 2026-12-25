import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ManagerPeopleBuildTests: XCTestCase {
    private func cafe(seed: Int = 5) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        e.hireOpeningTeam(companyID: id)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
        }
        return (e, id)
    }

    private func payTeamMember(_ e: inout GameEngine, _ id: Int, _ wage: Double) throws {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id), let first = s[staffAt: i].first else { return }
            s[staffAt: i] = s[staffAt: i].map { m in var m = m; if m.id == first.id { m.monthlyWage = wage }; return m }
        }
    }

    func testAManagersUsualPayIsAboveTheBestPaidPersonOnTheTeam() throws {
        var (e, id) = try cafe()
        e.update { s, data, _ in
            guard let co = s.company(id), let bd = data.catalog[co.type], let need = CompanySetup.minimumTeam(co, bd) else { return }
            _ = CompanySetup.hireTeam(&s, companyID: id, needs: [(role: need.role, count: 1)], data: data)
        }
        XCTAssertFalse(e.state.staff(of: try XCTUnwrap(e.state.company(id))).isEmpty)
        let before = e.goingRate(for: .manager, companyID: id)
        try payTeamMember(&e, id, before * 2)
        let co = try XCTUnwrap(e.state.company(id))
        let best = ManagerModel.bestPaidOnTeam(co, e.state)
        XCTAssertGreaterThan(best, before)
        XCTAssertGreaterThan(e.goingRate(for: .manager, companyID: id), best)
        let candidates = try XCTUnwrap(e.searchManagers(companyID: id))
        for c in candidates { XCTAssertGreaterThan(c.askingMonthlyWage, best) }
    }

    func testACompanyWithoutStaffKeepsTheSizeBasedPay() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(ManagerModel.bestPaidOnTeam(co, e.state), 0)
        XCTAssertEqual(e.goingRate(for: .manager, companyID: id), ManagerModel.sizeRate(company: co, state: e.state, data: e.data))
    }

    func testALosingCompanyGivesAProfitTargetItCanReach() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let m = GameCalendar.monthIndex(week: s.week)
            s.companies[i].activityHistory = (1...3).map { ActivityMonth(monthIndex: m - 4 + $0, revenue: 100_000, profit: -86_600) }
        }
        let co = try XCTUnwrap(e.state.company(id))
        let target = ManagerModel.profitTarget(of: co, e.state, data: e.data)
        XCTAssertLessThan(target, 0)
        XCTAssertGreaterThan(target, -20_000)
    }

    func testAHiredManagerGetsARatingTargetOneStepAboveARealPoorRating() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set(CompanyKey.reviewCount, 20)
            s.companies[i].set("rvS", 20 * 2.5)
        }
        let before = Reviews.rating(try XCTUnwrap(e.state.company(id)))
        let c = try XCTUnwrap(e.searchManagers(companyID: id))[0]
        XCTAssertEqual(e.hireManager(personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.3), .ok)
        let target = ManagerModel.ratingTarget(of: try XCTUnwrap(e.state.company(id)))
        XCTAssertGreaterThan(target, before)
        XCTAssertLessThan(target, ManagerModel.defaultRatingTarget)
    }

    func testProfitAWeekIsTheCompanysLastSevenDays() throws {
        var (e, id) = try cafe()
        let c = try XCTUnwrap(e.searchManagers(companyID: id))[0]
        XCTAssertEqual(e.hireManager(personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.3), .ok)
        for _ in 0..<14 { e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        let desk = try XCTUnwrap(e.managerDesk(companyID: id))
        let now = try XCTUnwrap(desk.targets.first { $0.id == "profit" }).now
        XCTAssertEqual(now, e.lastSevenDays(co).estimatedProfit, accuracy: 0.001)
    }

    func testNoManagerWordsUseTradeJargonOrSayCoversIs() {
        let jargon = ["covers", "throughput", "footfall", "pipeline", "cash conversion", "programme", "utilisation"]
        for v in ManagerVoice.vocab.values { XCTAssertFalse(jargon.contains { v.kpi.contains($0) }, v.kpi) }
        XCTAssertFalse(ManagerModel.typeTitles["host", default: ""].contains("Restaurant"))
    }
}

final class PersonStepsBuildTests: XCTestCase {
    private func shop() throws -> (GameEngine, Int, Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        e.update { s, data, _ in
            guard let co = s.company(id), let bd = data.catalog[co.type], let need = CompanySetup.minimumTeam(co, bd) else { return }
            _ = CompanySetup.hireTeam(&s, companyID: id, needs: [(role: need.role, count: 1)], data: data)
        }
        let worker = try XCTUnwrap(e.state.staff(of: try XCTUnwrap(e.state.company(id))).first).id
        return (e, id, worker)
    }

    func testTheRaiseThatKeepsALeaverReallyKeepsThem() throws {
        var (e, id, worker) = try shop()
        XCTAssertNil(e.raiseToStay(companyID: id, staffID: worker))
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s[staffAt: i] = s[staffAt: i].map { m in var m = m; m.noticeWeeks = 3; return m }
        }
        let rise = try XCTUnwrap(e.raiseToStay(companyID: id, staffID: worker))
        let before = try XCTUnwrap(e.state.staff(of: try XCTUnwrap(e.state.company(id))).first).monthlyWage
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            StaffTalks.raise(&s, companyIndex: i, staffID: worker, percent: rise / before, data: data)
        }
        XCTAssertEqual(try XCTUnwrap(e.state.staff(of: try XCTUnwrap(e.state.company(id))).first).noticeWeeks, 0)
    }

    func testTheReportCarriesItsFiguresAsNumbers() throws {
        let (e, id, worker) = try shop()
        let report = try XCTUnwrap(e.personReport(companyID: id, personID: worker))
        XCTAssertFalse(report.facts.isManager)
        XCTAssertGreaterThan(report.facts.cost, 0)
        XCTAssertNil(report.facts.tier)
    }
}
