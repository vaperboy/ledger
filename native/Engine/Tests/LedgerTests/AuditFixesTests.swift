import XCTest
import GameCore
import Countries
import Employees
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class AuditFixesTests: XCTestCase {
    private func cafe(seed: Int = 11) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { XCTFail("start"); throw CocoaError(.fileReadUnknown) }
        return (e, id)
    }

    private func hireOne(_ e: inout GameEngine, _ id: Int, wage: Double? = nil) {
        var pid = 0, ask = 0.0
        e.update { s, d, _ in let p = Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", state: &s, data: d); pid = p.id; ask = p.askingMonthlyWage }
        XCTAssertEqual(e.hire(personID: pid, companyID: id, monthlyWage: wage ?? ask * 1.2, terms: Hiring.Terms()), .ok)
    }

    func testLadderFactsCanAllCompleteInOrder() throws {
        var (e, id) = try cafe()
        func done(_ step: String) -> Bool { PlayerGoals.stepDone(step, e.state) }
        func claim(_ step: String) { XCTAssertTrue(done(step), "\(step) should be done") }
        XCTAssertFalse(done("week"), "no week has been played yet")
        claim("co")
        hireOne(&e, id)
        claim("staff")
        for _ in 0..<(7 * 12) where !(e.state.company(id)?.status == .open && done("week")) { e.nextDay(); for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) } }
        XCTAssertEqual(e.state.company(id)?.status, .open)
        claim("open")
        XCTAssertTrue(done("week"), "the week report is stored under 'w' and counts")
        claim("week")
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].priceLevel = 1 }
        XCTAssertFalse(done("sell"), "a price moved by a decision or a rival is not the owner setting prices")
        _ = e.setAllPrices(companyID: id, multiplier: e.data.balance.priceMultiplier(level: 1))
        claim("sell")
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].set("mkt", .object(["flyer": .object(["b": 500])])) }
        claim("ad")
        e.update { s, _, _ in
            s.addMessage(kind: "decision", from: "Test", title: "Decide", body: "", companyID: id, tone: "n", status: "open", options: [.option("A", ""), .option("B", "")], expiresWeek: s.week + 3)
        }
        let mid = e.state.messages.first { $0.title == "Decide" }!.id
        e.update { s, _, _ in
            let k = s.messages.firstIndex { $0.id == mid }!; s.messages[k].set("status", "done"); s.messages[k].set("pick", -1); s.messages[k].set("auto", 1)
        }
        XCTAssertFalse(done("inbox"), "an expired decision is not an answered one")
        e.update { s, _, _ in let k = s.messages.firstIndex { $0.id == mid }!; s.messages[k].set("pick", 0); s.messages[k].set("auto", 0) }
        claim("inbox")
        e.update { s, _, _ in var c = s.companies[s.companyIndex(id)!]; c.activityHistory = [ActivityMonth(monthIndex: 1, revenue: 10, profit: 5, retained: 0)]; s.companies[s.companyIndex(id)!] = c }
        claim("profit")
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].set("asst", .object(["npc": 1])) }
        claim("mgr")
    }

    func testEveryTrophyGroupIsOnTheWall() {
        let listed = Set(Trophies.groups.map { $0.id })
        for t in Trophies.all { XCTAssertTrue(listed.contains(t.group), "trophy \(t.id) is in group \(t.group), which the achievements screen does not list") }
        XCTAssertEqual(Trophies.all.filter { $0.group == "market" }.count, 9)
    }

    func testOneEmployerOnCostForPayrollAndQuotes() throws {
        let book = try CountryBook.bundled()
        for code in ["UK", "US", "DE", "PL", "NO"] {
            let c = book.countries.first { $0.code == code }!
            XCTAssertEqual(c.payrollFactor(monthlyWage: c.medianMonthlyWage), c.employerCostFactor, accuracy: 1e-9, code)
        }
        let uk = book.countries.first { $0.code == "UK" }!
        XCTAssertEqual(uk.employerOnCost(monthlyWage: 1000), uk.employerSocial + uk.employerPension + uk.employerInjury, accuracy: 1e-12)
    }

    func testMexicoPayrollFollowsTheContributionTableByWage() throws {
        let book = try CountryBook.bundled()
        let mx = book.countries.first { $0.code == "MX" }!
        let med = mx.medianMonthlyWage
        XCTAssertEqual(mx.payrollFactor(monthlyWage: med), mx.employerCostFactor, accuracy: 1e-9)
        XCTAssertLessThan(mx.payrollFactor(monthlyWage: med * 10), mx.employerCostFactor - 0.05, "capped contributions cost less on a high wage")
        var e = try GameEngine.newTestGame(countryCode: "MX", playerName: "T", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        hireOne(&e, id, wage: med * 10)
        let co = e.state.company(id)!
        let est = Payroll.weeklyCost(e.state.payrollMembers(of: co), country: mx)
        let holiday: Double = 1 + LabourRules(country: mx).leaveWeeks / 52 * 0.3
        var expected = 0.0
        for m in e.state.staff(of: co) { expected += m.monthlyWage * 12 / 52 * holiday * mx.payrollFactor(monthlyWage: m.monthlyWage) }
        XCTAssertTrue(e.state.staff(of: co).contains { $0.monthlyWage > med * 5 })
        XCTAssertEqual(est, expected, accuracy: 1e-6)
    }

    func testPayrollEstimateIncludesLeaveCoverLikeTheAccrual() throws {
        var (e, id) = try cafe()
        hireOne(&e, id)
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            let country = World(state: s, data: d).country(s.companies[i])
            let est = Payroll.weeklyCost(s.payrollMembers(of: s.companies[i]), country: country)
            let booked = CompanyCosts.wages(&s, companyIndex: i, d.catalog[s.companies[i].type]!, data: d)
            XCTAssertGreaterThan(est, 0)
            XCTAssertEqual(est, booked, accuracy: 1e-6, "the estimate and the accrual are the same function")
        }
    }

    func testUnknownInboxActionIsNotMarkedAnswered() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            s.addMessage(kind: "ask", from: "Test", title: "Mystery", body: "", companyID: id, tone: "n", status: "open", options: [.option("Yes", "")], action: "nope99", data: .null, expiresWeek: s.week + 5)
        }
        let mid = e.state.messages.first { $0.title == "Mystery" }!.id
        XCTAssertFalse(e.answer(messageID: mid, option: 0))
        XCTAssertEqual(e.state.messages.first { $0.id == mid }?.status, "open")
    }

    func testPausedSoftwarePlansDoNotChargeWhileClosed() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var eq = s.equipmentRecords(of: s.companies[i].id); eq["testsoft"] = .object(["sub": .object(["fee": 5200, "tier": 0])]); s.setEquipmentRecords(eq, for: s.companies[i].id)
            s.companies[i].status = .open
        }
        func closedWeekCost(pause: Bool) -> Double {
            var g = e
            XCTAssertEqual(g.closeCompany(companyID: id, weeks: 4, pauseSubscriptions: pause), .ok)
            var cost = 0.0
            g.update { s, d, _ in
                let i = s.companyIndex(id)!
                let before = s.companies[i].activity.total["oth"] ?? 0
                CompanyWeek.closedWeek(&s, i, d.catalog[s.companies[i].type]!, d)
                cost = (s.companies[i].activity.total["oth"] ?? 0) - before
            }
            return cost
        }
        let paused = closedWeekCost(pause: true), running = closedWeekCost(pause: false)
        XCTAssertEqual(running - paused, 5200.0 * 12 / 52, accuracy: 1.5)
    }
}
