import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Property
import Simulation

private extension GameEngine {
    mutating func cwWeek() { for _ in 0..<7 { _ = nextDay() } }
}

final class CityWorkTests: XCTestCase {
    private let share = CityServicesTuning.bundled.jobs.demandSharePercent

    private func start(_ trade: String, seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("could not start \(trade)") }
        e.update { s, d, _ in _ = CompanySetup.quickSetup(&s, companyID: id, data: d) }
        e.update { s, d, _ in offerEveryProduct(&s, companyID: id, data: d) }
        for _ in 0..<8 { e.cwWeek() }
        return (e, id)
    }

    private func sales(_ e: GameEngine, _ id: Int) -> Double { e.state.company(id)?.activity.total["rev"] ?? 0 }

    func testCityJobsNeverRaiseWeeklyIncome() throws {
        var traded = 0
        for trade in ["cleaning", "handy", "electrician", "plumber", "security", "estate"] {
            let (base, id) = try start(trade)
            var plain = base, city = base
            var paid = 0.0
            city.update { s, _, _ in
                guard let co = s.company(id) else { return }
                let each = (CityWork.room(co, sharePercent: share) / 4).rounded(.down)
                for n in 0..<4 where CityWork.accept(&s, companyID: id, jobID: "j\(n)", price: each, sharePercent: share) { paid += each }
            }
            if paid > 0 { traded += 1 }
            XCTAssertEqual(sales(city, id), sales(plain, id) + paid, accuracy: 1, trade)
            var waiting = paid
            for week in 0..<4 {
                plain.cwWeek()
                city.cwWeek()
                let owed = city.state.company(id).map { CityWork.owed($0) } ?? 0
                XCTAssertEqual(sales(city, id), sales(plain, id) + owed, accuracy: max(2, paid * 0.02), "\(trade) week \(week)")
                waiting = max(0, waiting - (plain.state.company(id)?.lastWeek.revenue ?? 0))
                XCTAssertEqual(owed, waiting, accuracy: max(2, paid * 0.02), "\(trade) week \(week)")
            }
        }
        XCTAssertGreaterThanOrEqual(traded, 3)
    }

    func testAJobIsTakenOnceAndNeverBeyondRealTakings() throws {
        var (e, id) = try start("cleaning")
        let room = e.state.company(id).map { CityWork.room($0, sharePercent: share) } ?? 0
        XCTAssertGreaterThan(room, 0)
        e.update { s, _, _ in
            XCTAssertFalse(CityWork.accept(&s, companyID: id, jobID: "big", price: room + 100, sharePercent: share))
            XCTAssertTrue(CityWork.accept(&s, companyID: id, jobID: "a", price: (room / 3).rounded(.down), sharePercent: share))
            XCTAssertFalse(CityWork.accept(&s, companyID: id, jobID: "a", price: 1, sharePercent: share))
        }
    }

    func testOldSavesHaveNoCityWorkAndDenserRoutesBurnLessFuel() throws {
        var (e, id) = try start("cleaning")
        let before = try XCTUnwrap(e.state.company(id))
        XCTAssertTrue(before.value(CompanyKey.cityWork).isNull)
        XCTAssertEqual(CityWork.owed(before), 0)
        XCTAssertEqual(CityWork.travelShare(before, week: e.state.week), 1)
        e.update { s, _, _ in CityWork.setTravel(&s, companyID: id, percent: 10) }
        let after = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(CityWork.travelShare(after, week: e.state.week), 0.5)
        XCTAssertEqual(CityWork.travelShare(after, week: e.state.week + 3), 1)
    }

    func testAServerPaidJobLandsInTheCompanyAndManagerNeedsAuthority() throws {
        var (e, id) = try start("cleaning")
        let before = sales(e, id)
        let pay = OnlineSettlement(id: "j1", amount: 500, currency: "GBP", kind: "city_job", label: "Cleaning done", companyKey: "own.\(id)")
        e.bookOnlineSettlements([pay])
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertGreaterThan(sales(e, id), before)
        XCTAssertEqual(CityWork.owed(co), sales(e, id) - before, accuracy: 1)
        XCTAssertEqual(ManagerModel.serviceLimit(of: co), 0)
        XCTAssertFalse(ManagerModel.acceptsService(co, price: 10))
        e.update { s, _, _ in
            ManagerModel.setServiceLimit(&s, companyID: id, amount: 900)
            ManagerModel.setAuthority(&s, companyID: id, authority: .fullTrust)
        }
        var after = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(ManagerModel.serviceLimit(of: after), 900)
        after.set("mgr", 1)
        XCTAssertTrue(ManagerModel.acceptsService(after, price: 900))
        XCTAssertFalse(ManagerModel.acceptsService(after, price: 901))
    }

    func testPayTheServerAlreadyHoldsStillLandsInTheCompanyOnce() throws {
        var (e, id) = try start("cleaning")
        let before = sales(e, id)
        let cash = e.state.cash
        let got = jsRound(500 * OnlineSettlements.rate("GBP", e.state, e.data))
        let pay = OnlineSettlement(id: "j2", amount: 0, currency: "GBP", kind: "city_job", label: "Job done", companyKey: "own.\(id)", accountAmount: 500)
        e.bookOnlineSettlements([pay])
        e.bookOnlineSettlements([pay])
        XCTAssertEqual(sales(e, id) - before, got, accuracy: 0.01)
        XCTAssertEqual(e.state.cash - cash, got, accuracy: 0.01)
        XCTAssertEqual(OnlineSettlements.walletBooked(e.state), 500, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testPayForACompanyThatHasGoneIsLeftToTheAccountSync() throws {
        var (e, _) = try start("cleaning")
        let cash = e.state.cash
        e.bookOnlineSettlements([OnlineSettlement(id: "j3", amount: 0, currency: "GBP", kind: "city_job", label: "Job done", companyKey: "own.999999", accountAmount: 500)])
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        XCTAssertEqual(OnlineSettlements.walletBooked(e.state), 0)
    }

    func testServerInboxDecodesAndCountsWhatWaits() throws {
        let raw = """
        {"jobs":[{"id":"j","placeID":"p","address":"1 Mill Street","area":0,"x":0,"y":0,"kind":"brokenLift","stage":"waiting","government":false,"market":1400,"trades":["electrician"],"openedAt":360000,"expiresAt":619200}],
         "toAnswer":[{"id":"o","sort":"order","fromID":"a","toID":"b","price":10,"quantity":2,"status":"approved","acceptedBy":"manager","expiresAt":619200}],
         "sent":[],"muted":[],"authority":{"own.1":500}}
        """
        let inbox = try JSONDecoder().decode(CityServiceInbox.self, from: Data(raw.utf8))
        XCTAssertEqual(inbox.waiting, 1)
        XCTAssertEqual(inbox.managerOrders.map(\.id), ["o"])
        XCTAssertEqual(inbox.jobs[0].mark.openedHour, 100)
        XCTAssertEqual(inbox.jobs[0].mark.dueHour, 172)
    }

    func testContractedTakingsAreDisplacedToo() throws {
        var (e, id) = try start("cleaning")
        let bd = try XCTUnwrap(e.data.catalog["cleaning"])
        let before = sales(e, id)
        e.update { s, d, _ in
            XCTAssertTrue(CityWork.accept(&s, companyID: id, jobID: "c", price: 700))
            guard let i = s.companyIndex(id) else { return }
            var ctx = CompanyWeek.WeekContext(units: 10, rev: 1000, cogs: 0, D: 10, cap: 10, util: 1, price: 100, paidDuringWeek: 0)
            ctx.acct = [(id: 1, rev: 800)]
            CompanyWeek.book(&s, i, bd, ctx, data: d)
        }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(CityWork.owed(co), 0)
        XCTAssertEqual(sales(e, id) - before, 1000, accuracy: 1)
        XCTAssertEqual(co.lastWeek.accountRevenue, 300, accuracy: 1)
    }
}
