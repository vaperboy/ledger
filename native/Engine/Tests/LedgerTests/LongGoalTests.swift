import XCTest
import GameCore
import Countries
import Finance
import Events
@testable import Businesses
@testable import Simulation

final class LongGoalTests: XCTestCase {
    private func game(_ trades: [String] = ["cafe", "barber"], seed: Int = 5) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            for trade in trades {
                guard case .success(let id) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) else { continue }
                Payments.injectCash(&s, companyID: id, amount: 5_000_000)
                _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
                if let i = s.companyIndex(id) { s.companies[i].status = .open; s.companies[i].openedWeek = s.week }
            }
        }
        return e
    }

    private func calendar(_ zone: String = "UTC") -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    func testDailyGoalsSayHowLongTheyLastUntilLocalMidnight() {
        let now = date("2026-12-25T18:48:00Z")
        XCTAssertEqual(PlayMissions.Period.day.secondsLeft(from: now, calendar: calendar()), 5 * 3_600 + 12 * 60)
        XCTAssertEqual(PlayMissions.Period.day.resetWords(from: now, calendar: calendar()), "Resets in 5 h 12 m")
        XCTAssertEqual(PlayMissions.Period.day.secondsLeft(from: now, calendar: calendar("Europe/Oslo")), 4 * 3_600 + 12 * 60)
    }

    func testWeeklyGoalsLastUntilTheirSetTurns() {
        let cal = calendar()
        let now = date("2026-12-25T12:00:00Z")
        let left = PlayMissions.Period.week.secondsLeft(from: now, calendar: cal)
        let turns = now.addingTimeInterval(left)
        let index = { (d: Date) -> Int in (cal.ordinality(of: .day, in: .era, for: d) ?? 0) / 7 }
        XCTAssertEqual(index(turns.addingTimeInterval(-1)), index(now))
        XCTAssertEqual(index(turns), index(now) + 1)
    }

    func testThePassPageKnowsHowMuchPlayXPCountedToday() throws {
        var e = try game(["cafe"])
        let today = SeasonCatalog.today()
        e.update { s, _, _ in
            PlayerLevel.award(&s, 20, today: today, play: true)
            XCTAssertEqual(PlayerLevel.passPlayXPUsed(s, today: today), 20)
            PlayerLevel.award(&s, 20, today: today, play: true)
            XCTAssertEqual(PlayerLevel.passPlayXPUsed(s, today: today), PlayerLevel.passPlayXPPerDay)
            PlayerLevel.award(&s, 40, today: today)
            XCTAssertEqual(PlayerLevel.passPlayXPUsed(s, today: today), PlayerLevel.passPlayXPPerDay)
            XCTAssertEqual(PlayerLevel.passPlayXPUsed(s, today: today + 1), 0)
        }
    }

    func testEveryLockedTrophyExceptTheUncountableOneSaysWhatItTakes() throws {
        let e = try game()
        let progress = Trophies.progress(e.state, data: e.data, context: e.context)
        let locked = Trophies.entries(e.state).filter { $0.reachedWeek == nil }.map(\.id)
        XCTAssertEqual(locked.filter { progress[$0] == nil }, ["acq"])
        for (id, p) in progress { XCTAssertFalse(p.need.isEmpty, id) }
    }

    func testALadderTrophyShowsTheValueNowAgainstTheSameTargetItsTestUses() throws {
        var e = try game()
        let before = Trophies.progress(e.state, data: e.data, context: e.context)
        let step = try XCTUnwrap(before["nw5b"])
        XCTAssertEqual(step.unit, .money)
        XCTAssertEqual(step.target, Trophies.netWorthMark(5e9, e.homeCurrency))
        XCTAssertEqual(step.now, Valuation.netWorth(e.state, trades: e.data.catalog, forGoals: true).total, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(before["co5"]).now, 2)
        XCTAssertEqual(try XCTUnwrap(before["co5"]).fraction, 0.4, accuracy: 0.001)
        e.update { s, data, ctx in _ = Trophies.check(&s, data: data, context: ctx) }
        for id in Trophies.entries(e.state).filter({ $0.reachedWeek != nil }).map(\.id) {
            XCTAssertNil(Trophies.progress(e.state, data: e.data, context: e.context)[id], id)
        }
    }

    func testARunningYearGoalShowsHowFarItIs() throws {
        var e = try game()
        let offered = e.groupYearGoals().options.map(\.kind)
        XCTAssertTrue(offered.contains(.grow) && offered.contains(.noLosers))
        XCTAssertTrue(e.setYearGoals([.grow, .noLosers]))
        let read = e.groupYearGoals()
        let grow = try XCTUnwrap(read.progress[YearGoalKind.grow.rawValue])
        XCTAssertEqual(grow.now, 2)
        XCTAssertEqual(grow.target, 4)
        XCTAssertEqual(grow.fraction, 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(read.daysLeft, 0)
        XCTAssertLessThanOrEqual(read.daysLeft, 372)
        e.nextDay()
        XCTAssertEqual(e.groupYearGoals().daysLeft, read.daysLeft - 1)
    }

    func testTheLogoOnAYearGoalCardIsTheOneTheYearEndGives() throws {
        var e = try game()
        let options = e.groupYearGoals().options
        let last = try XCTUnwrap(options.last { $0.unlockID != nil })
        let other = try XCTUnwrap(options.first { $0.kind != last.kind && $0.kind == .grow || $0.kind != last.kind })
        XCTAssertTrue(e.setYearGoals([other.kind, last.kind]))
        e.update { s, _, _ in
            var value = GroupYearGoals.load(s)
            if let i = value.picked.firstIndex(where: { $0.kind == other.kind }) { value.picked[i].target = 1e18; value.picked[i].kind = .profit }
            if let i = value.picked.firstIndex(where: { $0.kind == last.kind }) { value.picked[i].kind = .grow; value.picked[i].target = 1 }
            GroupYearGoals.save(&s, value)
        }
        e.closeYearGoals()
        XCTAssertEqual(e.groupYearGoals().result?.unlocked, [try XCTUnwrap(last.unlockID)])
    }

    func testAnOldYearGoalWithoutANamedLogoStillGivesOne() throws {
        var e = try game()
        XCTAssertTrue(e.setYearGoals([.grow, .noLosers]))
        e.update { s, _, _ in
            var value = GroupYearGoals.load(s)
            for i in value.picked.indices { value.picked[i].logo = nil; value.picked[i].target = 1; value.picked[i].kind = .grow }
            GroupYearGoals.save(&s, value)
        }
        e.closeYearGoals()
        XCTAssertEqual(e.groupYearGoals().result?.unlocked.count, 2)
    }

    func testAYearTrophyWonAgainCountsTheYearsAndTheCardStopsPromisingIt() throws {
        var e = try game()
        XCTAssertFalse(e.groupYearGoals().options.first { $0.kind == .grow }?.trophyWon ?? true)
        e.update { s, _, _ in
            Trophies.grant(&s, id: "yg_grow", text: "First.")
            Trophies.grant(&s, id: "yg_grow", text: "Second.")
            Trophies.grant(&s, id: "yg_grow", text: "Third.")
            Trophies.grant(&s, id: "million", text: "Once.")
            Trophies.grant(&s, id: "million", text: "Twice.")
        }
        let entries = Trophies.entries(e.state)
        XCTAssertEqual(entries.first { $0.id == "yg_grow" }?.times, 3)
        XCTAssertEqual(entries.first { $0.id == "million" }?.times, 1)
        XCTAssertTrue(e.groupYearGoals().options.first { $0.kind == .grow }?.trophyWon ?? false)
    }

    func testAMarkWithATrophyIsNotCelebratedTwiceInAnyCurrency() throws {
        for country in ["UK", "NO", "US", "JP"] {
            let e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9)
            let cur = e.homeCurrency
            let marks = (0..<20).filter { Milestones.isTrophyMark($0) }.map { Milestones.threshold($0, cur) }
            XCTAssertEqual(marks, Trophies.netWorthMarks.prefix(marks.count).map { Trophies.netWorthMark($0, cur) }, country)
            for i in 1..<20 { XCTAssertGreaterThan(Milestones.threshold(i, cur), Milestones.threshold(i - 1, cur), country) }
        }
    }

    func testPassingATrophyMarkAddsNoMilestoneMoment() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9)
        let cur = e.homeCurrency
        let mark = Trophies.netWorthMark(1e6, cur)
        e.update { s, data, ctx in
            s.rest["miles"] = .object(["w": .number(0), "r": .array([])])
            s.rest[StateKey.startingStory] = nil
            Ledger.move(&s, mark * 1.01 - Valuation.netWorth(s, trades: data.catalog, forGoals: true).total, why: "Test funds")
            Milestones.check(&s, data: data, currency: cur, weekClosed: false)
        }
        XCTAssertFalse(e.pendingCelebrations.contains { $0.title.hasPrefix("Net worth passed") })
        XCTAssertFalse(e.state.rest["miles"]?["r"].array.isEmpty ?? true)
    }

    func testMarksReachedBeforeTheSharedThresholdKeepTheAmountsTheyHad() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9)
        e.update { s, _, _ in s.rest["miles"] = .object(["w": .number(0), "r": .array([.number(1), .number(2)])]) }
        let cur = e.homeCurrency
        XCTAssertEqual(e.milestoneProgress.reached.map(\.amount), [cur.scaledPrice(100_000), cur.scaledPrice(250_000)])
        e.nextDay()
        XCTAssertEqual(e.milestoneProgress.reached.prefix(2).map(\.amount), [cur.scaledPrice(100_000), cur.scaledPrice(250_000)])
        XCTAssertEqual(e.milestoneProgress.next, Milestones.threshold(e.milestoneProgress.reached.count, cur))
    }

    func testGoalWordsPromiseOnlyWhatIsReal() throws {
        let words = Dictionary(uniqueKeysWithValues: PlayerGoals.ladderList.map { ($0.id, ($0.body, $0.reward)) })
        XCTAssertFalse(words["M4"]!.0.contains("on Home"))
        XCTAssertFalse(words["M5"]!.1.isEmpty)
        XCTAssertFalse(words["M7"]!.1.contains("ambition"))
        XCTAssertEqual(words["M9"]!.1, "")
    }

    func testNobodyIsAskedToPickAnAmbitionAndTheSixPathsStay() throws {
        var e = try game(["cafe"])
        for _ in 0..<(8 * 7) {
            if let c = e.dayCard { e.answerDecision(messageID: c.id, option: 0) }
            e.nextDay()
        }
        XCTAssertFalse(e.state.messages.contains { $0.title == "What do you want to build?" })
        XCTAssertEqual(Ambitions.paths.count, 6)
    }
}
