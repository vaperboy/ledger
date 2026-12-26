import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class EngagementTests: XCTestCase {
    func game(seed: Int = 4242, weeks: Int = 6, open: Bool = true) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for _ in 0..<(weeks * 7) { e.nextDay() }
        if open { Self.openPages(&e, id) }
        return (e, id)
    }

    static func openPages(_ e: inout GameEngine, _ id: Int) {
        e.update { s, _, ctx in
            s.rest["ldr"] = nil
            if let i = s.companyIndex(id) { s.companies[i].openedWeek = s.week - 40 }
            Unlocks.weekly(&s, context: ctx)
        }
    }

    private func play(_ e: inout GameEngine, days: Int) {
        for _ in 0..<days {
            e.nextDay()
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
        }
    }

    private func play(_ e: inout GameEngine, until limit: Int, _ what: String, _ cond: (GameEngine) -> Bool) {
        for _ in 0..<limit { if cond(e) { return }; play(&e, days: 1) }
        XCTAssertTrue(cond(e), "never happened: \(what)")
    }

    private func playPlans(_ e: inout GameEngine, until limit: Int, _ what: String, _ cond: (GameEngine) -> Bool) {
        for _ in 0..<limit {
            if cond(e) { return }
            let week: Int = e.state.week
            play(&e, days: 1)
            if e.state.week != week { e.update { s, data, _ in WeeklyFocus.offer(&s, data: data) } }
        }
        XCTAssertTrue(cond(e), "never happened: \(what)")
    }

    func testPagesStayClosedInTheFirstSessionAndOpenLater() throws {
        var (e, id) = try game(open: false)
        XCTAssertFalse(e.weeklyPlanOpen)
        e.update { s, _, ctx in
            if let i = s.companyIndex(id) { s.companies[i].openedWeek = s.week - 40 }
            Unlocks.weekly(&s, context: ctx)
        }
        XCTAssertEqual(e.state.rest["ldr"] != nil, e.weeklyPlanOpen == false, "the ladder holds the pages back")
        Self.openPages(&e, id)
        XCTAssertTrue(e.weeklyPlanOpen)
    }

    func testWeeklyPlanOffersOnePlanAnswerChangesBooksAndOutcomeIsToldNextWeek() throws {
        var (e, id) = try game()
        e.update { s, data, _ in WeeklyFocus.offer(&s, data: data) }
        let ask = try XCTUnwrap(e.openDecisions.first { $0.actionID == WeeklyFocus.action })
        XCTAssertEqual(ask.companyID, id)
        XCTAssertGreaterThanOrEqual(ask.options.count, 3)
        XCTAssertEqual(e.openDecisions.filter { $0.actionID == WeeklyFocus.action }.count, 1)
        XCTAssertEqual(e.weeklyPlan.openMessageID, ask.id)
        var cash0 = 0.0, mods0 = 0
        e.update { s, _, _ in cash0 = s.cash; mods0 = s.company(id)!.value("mods").array.count }
        XCTAssertTrue(e.answer(messageID: ask.id, option: 0))
        e.update { s, _, _ in
            XCTAssertLessThan(s.cash, cash0, "the push costs a little marketing")
            let mods = s.company(id)!.value("mods").array
            XCTAssertEqual(mods.count, mods0 + 1)
            XCTAssertEqual(mods.last?["m"].double ?? 0, 1 + WeeklyFocus.effect, accuracy: 1e-9)
        }
        XCTAssertEqual(e.weeklyPlan.planned, 1)
        play(&e, until: 21, "the outcome is told") { $0.state.newsMessages.contains { $0.title.hasPrefix("Last week's plan") } }
        XCTAssertEqual(e.weeklyPlanResults.count, 1)
        playPlans(&e, until: 14, "the next plan") { $0.openDecisions.contains { $0.actionID == WeeklyFocus.action && $0.id != ask.id } }
        let next = try XCTUnwrap(e.openDecisions.first { $0.actionID == WeeklyFocus.action })
        playPlans(&e, until: 21, "a newer plan after skipping one") { $0.openDecisions.contains { $0.actionID == WeeklyFocus.action && $0.id != next.id } }
        XCTAssertEqual(e.weeklyPlan.planned, 1)
        XCTAssertNotEqual(e.state.messages.first { $0.id == next.id }?.status, "open")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testPlannerPerkGrowsWithPlannedWeeksAndIsBounded() {
        XCTAssertEqual(WeeklyFocus.strength(0), WeeklyFocus.effect, accuracy: 1e-12)
        XCTAssertEqual(WeeklyFocus.strength(4), WeeklyFocus.effect * (1 + WeeklyFocus.perkStep), accuracy: 1e-12)
        XCTAssertEqual(WeeklyFocus.strength(400), WeeklyFocus.effect * (1 + WeeklyFocus.perkStep * Double(WeeklyFocus.perkTiers)), accuracy: 1e-12)
        XCTAssertLessThanOrEqual(WeeklyFocus.strength(400), 0.06)
    }

    func testTheIdleReminderNeverAsksForANotebookAnswer() throws {
        var (e, _) = try game(open: false)
        Self.openPages(&e, e.state.companies[0].id)
        let r = SessionHooks.reminders(e.state)
        XCTAssertFalse(r.contains { $0.title == "The Desk" })
        XCTAssertTrue(r.allSatisfy { ["ledger.expiry", "ledger.goal", "ledger.idle"].contains($0.id) })
    }
}
