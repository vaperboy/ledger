import XCTest
import GameCore
import Countries
import Finance
@testable import Events
@testable import Businesses
@testable import SaveSystem
@testable import Simulation

final class MissionsReworkTests: XCTestCase {
    private func setupGame(seed: Int = 4242, ladder: Bool = true) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
            let i = s.companyIndex(id)!
            var p = Hiring.generateCandidate(role: "waiter", company: s.company(id), tier: "mid", state: &s, data: data)
            p.employerID = id
            s.people[p.id] = p
            var m = StaffMember(raw: [:])
            m.id = p.id; m.role = "waiter"; m.monthlyWage = 300_000; m.hiredWeek = s.week
            s[staffAt: i].append(m)
        }
        if !ladder { e.update { s, _, _ in s.rest["ldr"] = nil } }
        XCTAssertNotEqual(id, 0)
        return (e, id)
    }
    private func days(_ e: inout GameEngine, _ n: Int) {
        for _ in 0..<n { e.nextDay(); for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) } }
    }
    private func trophyCheck(_ e: inout GameEngine) { e.update { s, d, c in Trophies.check(&s, data: d, context: c) } }
    private func got(_ e: GameEngine, _ id: String) -> Bool { Trophies.entries(e.state).contains { $0.id == id && $0.reachedWeek != nil } }

    func testSetupStepsEarnAtMostOneAwardInTheFirstFourteenDays() throws {
        var (e, _) = try setupGame(ladder: false)
        days(&e, 14)
        let setupAwards = e.pendingAwards().filter { !$0.title.contains("Net worth") && !$0.title.contains("million") && !$0.title.hasPrefix("New rank") && !$0.title.hasPrefix("Level ") }
        XCTAssertLessThanOrEqual(setupAwards.count, 1, "\(setupAwards.map { $0.title })")
        let trophies = Trophies.entries(e.state).filter { $0.reachedWeek != nil }.map { $0.id }
        XCTAssertFalse(trophies.contains("cust") || trophies.contains("emp") || trophies.contains("mgr") || trophies.contains("branch"), "\(trophies)")
    }

    func testSetupStepsStaySilent() throws {
        var (e, _) = try setupGame(ladder: false)
        days(&e, 7)
        XCTAssertTrue(PlayerGoals.stepDone("co", e.state))
        XCTAssertFalse(e.pendingCelebrations.contains { $0.kind == "goal" }, "no popup for a setup step")
    }

    func testResultAwardsFireWhenTheirConditionIsMet() throws {
        var (e, id) = try setupGame()
        days(&e, 1)
        trophyCheck(&e)
        for t in ["q3", "emp", "mgr", "cust", "debt0"] { XCTAssertFalse(got(e, t), t) }
        e.update { s, data, _ in
            let i = s.companyIndex(id)!
            s.companies[i].activityHistory = (1...3).map { ActivityMonth(monthIndex: $0, revenue: 100, profit: 10, retained: 0) }
            s.companies[i].status = .open
            var m = Hiring.generateCandidate(role: "manager", company: s.companies[i], state: &s, data: data)
            m.employerID = id
            s.people[m.id] = m
            s.appointManager(personID: m.id, ofBusiness: s.companies[i].id, monthlyWage: 0)
            s.companies[i].set("lastW", .object(["units": 25, "rev": 100]))
            s.week += 8
        }
        trophyCheck(&e)
        for t in ["q3", "emp", "mgr", "cust"] { XCTAssertTrue(got(e, t), t) }
        XCTAssertTrue(PlayerGoals.stepDone("mgr", e.state))
        e.update { s, _, _ in var l = Loan(raw: [:]); l.id = s.makeID(); l.balance = 1; s.loans.append(l) }
        trophyCheck(&e)
        XCTAssertFalse(got(e, "debt0"))
        e.update { s, _, _ in s.loans = [] }
        trophyCheck(&e)
        XCTAssertTrue(got(e, "debt0"))
    }

    func testDeterministicAndSurvivesSaveReload() throws {
        var a = try setupGame().0, b = try setupGame().0
        days(&a, 20); days(&b, 20)
        XCTAssertEqual(a.pendingAwards(), b.pendingAwards())
        XCTAssertEqual(a.state, b.state)
        a.update { s, _, _ in Celebrations.add(&s, kind: "trophy", title: "T", detail: "d", art: "trophy.money", tier: 2) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("missions-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try SaveStore(directory: dir)
        try store.save(a.state, summary: store.summary(of: a.state, trades: a.data.catalog))
        let (data, events, marketing) = try GameEngine.loadResources()
        let back = GameEngine(state: try store.load(), data: data, events: events, marketing: marketing)
        XCTAssertEqual(back.pendingAwards(), a.pendingAwards())
        let info = try XCTUnwrap(back.pendingAwards().last)
        XCTAssertEqual(info.artKey, "trophy.money"); XCTAssertEqual(info.tier, 2); XCTAssertEqual(info.title, "T")
    }

    func testANewGameFormatsItsOpeningNewsInItsOwnCountryStyleWhateverGameCameBefore() throws {
        let fresh = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1)
        _ = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 1)
        let afterNorway = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1)
        XCTAssertEqual(afterNorway.state.rest["news"]?.array.first?["t"].string, fresh.state.rest["news"]?.array.first?["t"].string)
        XCTAssertFalse(afterNorway.state.rest["news"]?.array.first?["t"].string.contains("\u{00A0}%") ?? true)
    }

    func testEarnedAwardsAndOldQueueEntriesStayAsTheyWere() throws {
        var (e, _) = try setupGame()
        e.update { s, _, _ in
            s.rest["ach28"] = .object(["cust": .object(["w": 1, "t": "old", "old": false])])
            s.rest["cele"] = .array([.object(["id": 1, "k": "goal", "t": "Old", "d": "", "r": "", "w": 0])])
        }
        trophyCheck(&e)
        XCTAssertTrue(got(e, "cust"))
        let old = try XCTUnwrap(e.pendingAwards().first)
        XCTAssertEqual(old.title, "Old"); XCTAssertEqual(old.artKey, "goal"); XCTAssertEqual(old.tier, 1)
    }
}
