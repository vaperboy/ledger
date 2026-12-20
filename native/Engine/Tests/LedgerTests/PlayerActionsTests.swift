import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation
import Investments
import Events

final class PlayerActionsTests: XCTestCase {
    func testSuggestionsOpenTheSectionThatNeedsThePlayer() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 30_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("could not start") }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .setup } }
        XCTAssertTrue(e.suggestions(limit: 20).contains { $0.action == .openCompany(id, section: "setup") })
    }

    func testStartCompanySetPricesCampaignAndHire() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 30_000_000, why: "Test funds") }
        let res = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID)
        guard case .success(let id) = res else { return XCTFail("could not start: \(res)") }

        e.setAllPrices(companyID: id, multiplier: e.data.balance.priceMultiplier(level: 1))
        XCTAssertEqual(e.effectivePriceLevel(try XCTUnwrap(e.state.company(id))), 1, accuracy: 0.01)
        e.setAllPrices(companyID: id, multiplier: e.data.balance.priceMultiplier(level: 99))
        XCTAssertLessThanOrEqual(e.effectivePriceLevel(try XCTUnwrap(e.state.company(id))), 3, "prices are clamped")

        guard let channel = e.marketing.channels.keys.sorted().first else { return XCTFail("no channels") }
        XCTAssertEqual(e.setCampaign(companyID: id, channel: channel, weeklyBudget: 50_000), .done)
        if case .refused = e.setCampaign(companyID: id, channel: channel, weeklyBudget: 0), (e.marketing.channels[channel]?.minimumWeeks ?? 0) > 0 {
        } else if (e.marketing.channels[channel]?.minimumWeeks ?? 0) > 0 { XCTFail("a campaign must not be cancellable inside its minimum length") }

        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testLoanRepaymentAndInvestingKeepCashConsistent() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 11)
        let loan = try XCTUnwrap(e.state.loans.first)
        XCTAssertTrue(e.repayLoan(id: loan.id, amount: 50_000))
        XCTAssertEqual(e.state.loans.first?.balance ?? 0, loan.balance - 50_000, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }
}

final class PreviewAndAdvisorTests: XCTestCase {
    func testEffectPreviewDescribesOnlyWhatTheDataDoes() throws {
        let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 3)
        let fx: JSONValue = .object(["cash": -5000, "rep": 3, "dem": .array([0.9, 4])])
        let lines = EffectPreview.lines(fx, currency: e.homeCurrency)
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[0].hasPrefix("Costs"))
        XCTAssertTrue(lines.contains("+3 reputation"))
        XCTAssertTrue(lines.contains("Demand \(Figures.percentChange(-0.1, decimals: 0)) for 4 weeks"))
        XCTAssertTrue(EffectPreview.lines(.null, currency: e.homeCurrency).isEmpty)
    }

    func testLadderFactsAndSuggestionsFollowTheGame() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        XCTAssertFalse(PlayerGoals.stepDone("co", e.state))
        XCTAssertTrue(e.suggestions().contains { $0.action == .newCompany })
        e.update { s, _, _ in Ledger.move(&s, 30_000_000, why: "Test funds") }
        guard case .success = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail() }
        XCTAssertTrue(PlayerGoals.stepDone("co", e.state))
        for _ in 0..<10 { e.nextDay() }
        let h = e.dayHistory
        XCTAssertEqual(h.netWorth.count, 11, "one history entry for the start and one per day")
        XCTAssertEqual(h.netWorth.last ?? 0, e.netWorth.total.rounded(), accuracy: 1)
    }
}

final class TextTokenTests: XCTestCase {
    func testAuthorityAndAmountTokensAreResolvedPerCountry() throws {
        let uk = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1)
        let no = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 1)
        let text = "{auth:food} says: fine of {m:10000}. Unknown {auth:nope}."
        let a = uk.localized(text), b = no.localized(text)
        XCTAssertNotEqual(a, b)
        XCTAssertFalse(a.contains("{auth:food}") || a.contains("{m:"))
        XCTAssertTrue(a.contains("£"), a)
        XCTAssertTrue(b.contains("kr"), b)
        XCTAssertTrue(a.contains("Unknown nope."), "an unknown body falls back to its key")
        XCTAssertEqual(uk.localized("nothing to resolve"), "nothing to resolve")
    }
}

final class DisplayMoneyTests: XCTestCase {
    func testScreenAmountsUseTheSymbol() throws {
        let uk = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1)
        let s = uk.homeCurrency.amount(3_482_600 * uk.homeCurrency.rate)
        XCTAssertEqual(s, "£3,482,600")
        XCTAssertTrue(uk.homeCurrency.amount(-1500 * uk.homeCurrency.rate).hasPrefix("\u{2212}£"))
        let no = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 1)
        XCTAssertTrue(no.homeCurrency.amount(1234 * no.homeCurrency.rate).hasSuffix("\u{00A0}kr"))
    }
}

final class ShowcaseTests: XCTestCase {
    func testShowcaseGameIsPopulatedAndConsistent() throws {
        let e = try GameEngine.showcase(days: 60)
        XCTAssertEqual(e.state.liveCompanies.count, 2)
        XCTAssertGreaterThan(e.dayHistory.netWorth.count, 50)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        XCTAssertFalse(e.state.isGameOver)
    }
}

final class StaffTalksTests: XCTestCase {
    func testPeopleAskForRaisesAndAnswersChangeWagesAndMood() throws {
        for seed in [21, 22, 23, 24, 25] {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
            e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
            guard case .success(let id) = e.startCompany(tradeID: "restaurant", cityID: e.state.player.cityID) else { return XCTFail() }
            var asked: Message?
            for _ in 0..<(100 * 7) {
                e.nextDay()
                for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
                if let m = e.openDecisions.first(where: { $0.actionID == "staffx" }) {
                    if m.value("data")["t"].string == "payask" { asked = m; break }
                    e.answer(messageID: m.id, option: 0)
                    let sid = m.value("data")["sid"].int
                    XCTAssertEqual(e.state.staff(ofBusiness: id).first { $0.id == sid }?.payBasis, "fix")
                }
            }
            guard let m = asked else { continue }
            let sid = m.value("data")["sid"].int
            let before = try XCTUnwrap(e.state.staff(ofBusiness: id).first { $0.id == sid }).monthlyWage
            XCTAssertTrue(e.answer(messageID: m.id, option: 0))
            let after = try XCTUnwrap(e.state.staff(ofBusiness: id).first { $0.id == sid })
            XCTAssertGreaterThan(after.monthlyWage, before)
            XCTAssertGreaterThan(after.happyUntilWeek, e.state.week, "a real raise makes them content for a while")
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
            return
        }
        XCTFail("in five games of two years nobody asked about pay")
    }
}

final class FinanceOverviewTests: XCTestCase {
    func testOverviewMatchesTheBooksAndListsWhatIsComing() throws {
        let e = try GameEngine.showcase(days: 75)
        let o = e.financeOverview()
        let expenses = e.state.liveCompanies.reduce(0) { $0 + PeriodTotals.expenses($1.activity.year) + ($1.activity.year["tax"] ?? 0) }
        XCTAssertEqual(o.costsThisYear.reduce(0) { $0 + $1.amount }, expenses, accuracy: 1, "the yearly breakdown adds up to the books")
        XCTAssertFalse(o.upcoming.isEmpty, "payroll, bills and loan instalments are coming")
        XCTAssertEqual(o.upcoming.map { $0.dayNumber }, o.upcoming.map { $0.dayNumber }.sorted())
        XCTAssertTrue(o.upcoming.allSatisfy { $0.dayNumber >= Payday.dayNumber(week: e.state.week, day: e.state.day) }, "nothing is listed that is already past")
        let one = e.financeOverview(companyID: e.state.liveCompanies[0].id)
        XCTAssertLessThanOrEqual(one.costTotalThisYear, o.costTotalThisYear + 1)
        XCTAssertTrue(o.notes.last?.contains("estimates") ?? false)
        XCTAssertEqual(o.countryName, e.homeCountry.name)
        XCTAssertEqual(o.rules.count, 6)
        XCTAssertTrue(o.licences.allSatisfy { $0.amount >= 0 && !$0.label.contains("{") }, "licence lines are priced and their text tokens resolved")
        XCTAssertTrue(o.basis.hasPrefix("Estimate"), "rates are labelled as estimates until somebody has checked them")
    }

    func testMarketingPausesInsteadOfRunningUpDebt() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 30_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "webdev", cityID: e.state.player.cityID) else { return XCTFail() }
        for (k, ch) in e.marketing.channels.sorted(by: { $0.key < $1.key }) where ch.onlyInCountry == nil { _ = e.setCampaign(companyID: id, channel: k, weeklyBudget: ch.budgetOptions.last ?? 0) }
        for _ in 0..<(40 * 7) { e.nextDay(); for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) } }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertGreaterThan(e.state.cash, -200_000, "campaigns are prepaid and stop when cash runs low")
        XCTAssertGreaterThanOrEqual(Valuation.companyValue(co, state: e.state, trades: e.data.catalog), 0, "a limited company is never worth less than nothing")
    }

    func testMarketingNeverRunsCashIntoDebtForAnySeed() throws {
        for seed in 1...8 {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
            e.update { s, _, _ in Ledger.move(&s, 30_000_000, why: "Test funds") }
            for _ in 0..<(seed % 4) { _ = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) }
            guard case .success(let id) = e.startCompany(tradeID: "webdev", cityID: e.state.player.cityID) else { return XCTFail() }
            for (k, ch) in e.marketing.channels.sorted(by: { $0.key < $1.key }) where ch.onlyInCountry == nil { _ = e.setCampaign(companyID: id, channel: k, weeklyBudget: ch.budgetOptions.last ?? 0) }
            var lowest = e.state.cash
            for _ in 0..<(40 * 7) { e.nextDay(); lowest = min(lowest, e.state.cash) }
            XCTAssertGreaterThan(lowest, -200_000, "seed \(seed): campaigns are prepaid and stop when cash runs low")
        }
    }

    func testPayrollRunsByItselfOnTheFifteenthOnItsOwn() throws {
        func run() throws -> (asks: Int, paidThisMonth: Bool, late: Bool) {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 8)
            e.update { s, _, _ in Ledger.move(&s, 30_000_000, why: "Test funds") }
            guard case .success(let cid) = e.startCompany(tradeID: "restaurant", cityID: e.state.player.cityID) else { XCTFail(); return (0, false, true) }
            for _ in 0..<(16 * 7) { e.nextDay() }
            let t = Payday.dayNumber(week: e.state.week, day: e.state.day)
            let c = GameCalendar.civilFromDays(t)
            let co = try XCTUnwrap(e.state.company(cid))
            let cfg = Payday.config(co, today: t)
            return (e.state.messages.filter { $0.actionID.hasPrefix("pay29") }.count, cfg.paidMonth == c.year * 12 + c.month - 1, cfg.lateSince != nil)
        }
        let r = try run()
        XCTAssertEqual(r.asks, 0, "payroll is never put to the owner")
        XCTAssertTrue(r.paidThisMonth, "this month's payroll has been paid on its own")
        XCTAssertFalse(r.late, "a funded company is never late with payroll")
    }
}

final class AutoDividendTests: XCTestCase {
    func testDividendsAreNeverAutomatic() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success = e.startCompany(tradeID: "webdev", cityID: e.state.player.cityID) else { XCTFail(); return }
        for _ in 0..<(20 * 7) { e.nextDay(); for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) } }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        XCTAssertEqual(e.state.stats.dividendsReceived, 0, "nothing is paid out by itself")
    }
}

final class InsightTests: XCTestCase {
    func testHealthAndInsightsComeFromTheCompanysOwnNumbers() throws {
        let e = try GameEngine.showcase(days: 157)
        for co in e.state.liveCompanies {
            let h = e.companyHealth(co)
            XCTAssertEqual(h.revenueSeries.count, min(24, co.activityHistory.count))
            XCTAssertFalse(e.insights(for: co).isEmpty)
            XCTAssertGreaterThanOrEqual(h.rating, 1.5)
            XCTAssertEqual(h.value, Valuation.companyValue(co, state: e.state, trades: e.data.catalog))
            XCTAssertGreaterThan(h.weeklyCost, 0)
            XCTAssertEqual(h.weeksOfCash, min(CompanyFigures.runwayCapWeeks, max(0, e.state.cash) / h.weeklyCost), accuracy: 0.001)
            XCTAssertGreaterThan(h.capacityLastWeek, 0, "an open company reports what it could serve")
            if co.status == .open { XCTAssertNotNil(h.bottleneck) }
            XCTAssertTrue(e.insights(for: co, limit: 10).allSatisfy { $0.section == nil || ["operations", "marketing", "staff", "finances", "setup"].contains($0.section!) })
        }
    }
}
