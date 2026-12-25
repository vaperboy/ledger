import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class DayReportTests: XCTestCase {
    private func cafeEngine() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        return (e, id)
    }

    func testEachDayReportsTheBooksAndSalesOfThatDay() throws {
        var (e, id) = try cafeEngine()
        XCTAssertNotEqual(id, 0)
        var sold = 0
        var booked = false
        for _ in 0..<21 {
            let before = e
            let out = e.nextDay()
            guard !out.gameOver else { break }
            let r = e.dayReport(from: before, fresh: out.newMessages)
            XCTAssertEqual(r.week, e.state.week)
            XCTAssertEqual(r.day, e.state.day)
            guard let co = r.companies.first(where: { $0.id == id }) else { return XCTFail("the company is in the day report") }
            let after = e.state.companies.first { $0.id == id }!
            let log = DailyTrade.soldOn(after, week: e.state.week, day: e.state.day)
            XCTAssertEqual(co.units, Int(log["u"].double.rounded()))
            XCTAssertEqual(co.sales, log["r"].double, accuracy: 0.01)
            XCTAssertEqual(co.profit, DayAccrual.profitToday(after), accuracy: 0.01)
            XCTAssertEqual(co.costs, max(0, co.sales - co.profit), accuracy: 0.01)
            XCTAssertEqual(r.units, r.companies.reduce(0) { $0 + $1.units })
            XCTAssertEqual(r.sales, r.companies.reduce(0) { $0 + $1.sales }, accuracy: 0.01)
            XCTAssertEqual(r.profit, e.dayResult?.profit ?? r.profit, accuracy: 1)
            XCTAssertGreaterThanOrEqual(r.moneyIn, 0)
            XCTAssertGreaterThanOrEqual(r.moneyOut, 0)
            booked = booked || !r.lines.isEmpty
            sold += r.units
        }
        XCTAssertGreaterThan(sold, 0)
        XCTAssertTrue(booked)
    }

    func testTheFirstDayComparesWithTheMoneyAfterOpening() throws {
        var (e, _) = try cafeEngine()
        let before = e
        let out = e.nextDay()
        let r = e.dayReport(from: before, fresh: out.newMessages)
        XCTAssertEqual(r.cashChange, e.state.cash - before.state.cash, accuracy: 1)
        XCTAssertEqual(r.netWorthChange, e.netWorth.total - before.netWorth.total, accuracy: 1)
        let shown = try XCTUnwrap(e.netWorthChange(days: 30))
        XCTAssertEqual(shown.amount, e.netWorth.total - before.netWorth.total, accuracy: 1.5)
    }

    func testTheDayCarriesItsNewsAndWhatWaitsForThePlayer() throws {
        var (e, _) = try cafeEngine()
        let before = e
        let out = e.nextDay()
        e.update { s, _, _ in
            s.note("A big order", tone: "good")
            s.note("A fine arrived", tone: "bad")
            s.note("Just so you know")
        }
        let ask = Message(raw: ["title": .string("Approve the budget"), "tone": .string("n"), "status": .string("open"), "opts": .array([.option("Ok")])])
        let letter = Message(raw: ["title": .string("A letter"), "tone": .string("n"), "kind": .string("doc"), "status": .string("done")])
        let r = e.dayReport(from: before, fresh: out.newMessages + [ask, letter])
        XCTAssertTrue(r.good.contains("A big order"))
        XCTAssertTrue(r.bad.contains("A fine arrived"))
        XCTAssertTrue(r.notes.contains("Just so you know"))
        XCTAssertTrue(r.messages.contains("A letter"))
        XCTAssertFalse(r.messages.contains("Approve the budget"))
        XCTAssertEqual(r.waiting, e.openDecisions.map(\.title).filter { !$0.isEmpty })
    }

    func testTheLinesAddUpToTheDayResultAndToEachBusinessDayProfit() throws {
        var (e, id) = try cafeEngine()
        var checked = 0
        for _ in 0..<21 {
            let before = e
            let out = e.nextDay()
            guard !out.gameOver else { break }
            let r = e.dayReport(from: before, fresh: out.newMessages)
            XCTAssertEqual(r.resultLines.reduce(0) { $0 + $1.amount }, r.profit, accuracy: 0.01)
            for co in r.companies {
                let mine = r.resultLines.flatMap(\.businesses).filter { $0.id == co.id }.reduce(0) { $0 + $1.amount }
                XCTAssertEqual(mine, co.profit, accuracy: 0.01)
            }
            for line in r.lines {
                XCTAssertEqual(line.amount, line.businesses.reduce(0) { $0 + $1.homeAmount }, accuracy: 0.01)
                for business in line.businesses where !business.items.isEmpty {
                    XCTAssertEqual(business.items.reduce(0) { $0 + $1.amount }, business.amount, accuracy: 0.01, line.id)
                }
            }
            if r.lines.contains(where: { $0.id == "revenue" && $0.businesses.contains { $0.id == id } }) { checked += 1 }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testTheLinesCarryRevenueSuppliesAndRentForACafe() throws {
        var (e, _) = try cafeEngine()
        var seen: Set<String> = []
        var itemised = false
        for _ in 0..<14 {
            let before = e
            let out = e.nextDay()
            guard !out.gameOver else { break }
            let r = e.dayReport(from: before, fresh: out.newMessages)
            seen.formUnion(r.lines.map(\.id))
            itemised = itemised || r.lines.contains { $0.id == "revenue" && $0.businesses.contains { !$0.items.isEmpty } }
        }
        XCTAssertTrue(seen.isSuperset(of: ["revenue", "supplies", "rent"]), "\(seen)")
        XCTAssertTrue(itemised)
    }

    func testDailyFixedCostsAreSplitByTheWeeklyAmountsAndOneOffsStandAlone() throws {
        let (e, id) = try cafeEngine()
        var facts = GameState.DayCompanyFacts()
        facts.daily = false
        facts.slotDay = false
        facts.fixed = 1000
        facts.week = [GameState.DayCost(book: "wages", name: "Pay", amount: 3000), GameState.DayCost(book: "rent", name: "Rent", amount: 1000)]
        facts.today = [GameState.DayCost(book: "oth", name: "Staff training", amount: 2500)]
        facts.made = -3500
        let co = try XCTUnwrap(e.state.company(id))
        let parts = e.moneyLines(co, facts: facts, booked: [:], soldRevenue: 0, made: facts.made).mapValues { $0.reduce(0) { $0 + $1.amount } }
        XCTAssertEqual(parts["wages"] ?? 0, -750, accuracy: 0.01)
        XCTAssertEqual(parts["rent"] ?? 0, -250, accuracy: 0.01)
        XCTAssertEqual(parts["oneoff"] ?? 0, -2500, accuracy: 0.01)
        XCTAssertNil(parts["other"])
    }

    func testAPaymentIsNeverListedBothAsARunningCostAndAsAOneOff() throws {
        let (e, id) = try cafeEngine()
        var facts = GameState.DayCompanyFacts()
        facts.daily = false
        facts.slotDay = false
        facts.fixed = 400
        facts.week = [GameState.DayCost(book: "oth", name: "Cleaning", amount: 2000), GameState.DayCost(book: "acc", name: "Bookkeeping", amount: 800)]
        facts.today = [GameState.DayCost(book: "oth", name: "Staff training", amount: 2500), GameState.DayCost(book: "fin", name: "Loan fee", amount: 300)]
        facts.made = -3200
        let co = try XCTUnwrap(e.state.company(id))
        let parts = e.moneyLines(co, facts: facts, booked: [:], soldRevenue: 0, made: facts.made)
        XCTAssertEqual(Set((parts["other"] ?? []).map(\.label)), ["Cleaning", "Bookkeeping"])
        XCTAssertEqual(Set((parts["oneoff"] ?? []).map(\.label)), ["Staff training", "Loan fee"])
        XCTAssertEqual(parts.values.flatMap { $0 }.reduce(0) { $0 + $1.amount }, facts.made, accuracy: 0.01)
        let labels = parts.values.flatMap { $0 }.map(\.label)
        XCTAssertEqual(labels.count, Set(labels).count, "\(labels)")
    }

    func testTheWeeklyRunRecordsWhatRecursByBook() throws {
        var (e, id) = try cafeEngine()
        for _ in 0..<14 { e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        let kept = co.value(CompanyKey.dayAccrual)["fp"].array
        XCTAssertGreaterThan(kept.filter { $0["b"].string == "rent" }.reduce(0) { $0 + $1["a"].double }, 0)
    }

    func testAOneOffPaymentIsNamedWhenItsLineIsOpened() throws {
        var (e, id) = try cafeEngine()
        let before = e
        let out = e.nextDay()
        e.update { s, _, _ in
            _ = Payments.companyPays(&s, companyID: id, amount: 800, category: "oth", label: "Staff training")
            s.transient.dayFacts[id]?.today.append(GameState.DayCost(book: "oth", name: "Staff training", amount: 800))
            s.transient.dayFacts[id]?.made -= 800
        }
        let r = e.dayReport(from: before, fresh: out.newMessages)
        let line = try XCTUnwrap(r.lines.first { $0.id == "oneoff" })
        XCTAssertEqual(line.label, "One-off payments")
        XCTAssertNotNil(line.note)
        let business = try XCTUnwrap(line.businesses.first { $0.id == id })
        XCTAssertTrue(business.items.contains { $0.label == "Staff training" })
        XCTAssertEqual(business.items.reduce(0) { $0 + $1.amount }, business.amount, accuracy: 0.01)
    }

    func testTheLineNamesAreEverydayWords() throws {
        let names = Dictionary(uniqueKeysWithValues: GameEngine.dayLineOrder.map { ($0.id, $0.label) })
        XCTAssertEqual(names["revenue"], "Sales")
        XCTAssertEqual(names["equipment"], "Equipment wear")
    }

    func testTheDayCardsAndOffersUseEverydayWords() throws {
        var (e, id) = try cafeEngine()
        for _ in 0..<60 where e.dayCard == nil {
            e.nextDay()
        }
        let card = try XCTUnwrap(e.dayCard)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertFalse(card.title.contains(co.name), card.title)
        for option in card.value("opts").array {
            let text = option["d"].string
            XCTAssertFalse(text.contains(" today."), text)
            XCTAssertTrue(text.contains("next open day") || text.contains(" days."), text)
        }
    }

    func testTheCheaperRentOfferSaysWhoPaysAndWhatIsLeft() throws {
        var (e, id) = try cafeEngine()
        e.update { s, _, _ in s.arrangePremises(businessID: id, squareMetres: 40, monthlyRent: 520 * 52 / 12) }
        let co = try XCTUnwrap(e.state.company(id))
        var offer: DayOffer?
        for seed in 0..<80 where offer?.kind != .cheapLease {
            var random = HashedRandom("lease\(seed)")
            var s = e.state
            offer = DayOffers.make(&s, data: e.data, figures: [id: DayFigures(revenue: 2_000)], random: &random)
        }
        let lease = try XCTUnwrap(offer)
        XCTAssertEqual(lease.kind, .cheapLease)
        XCTAssertEqual(lease.title, "Cheaper rent at \(co.name)")
        XCTAssertTrue(lease.detail.hasPrefix("\(co.name) pays \(e.currency(for: co).amount(lease.fee)) now."), lease.detail)
        XCTAssertTrue(lease.detail.contains("You keep about "), lease.detail)
        XCTAssertFalse(lease.detail.lowercased().contains("lease"), lease.detail)
    }

    func testALostCustomerDayExplainsWhoLeftAndWhy() throws {
        var (e, id) = try cafeEngine()
        let before = e
        let out = e.nextDay()
        e.update { s, _, _ in s.transient.dayFacts[id]?.leaving = 6 }
        let r = e.dayReport(from: before, fresh: out.newMessages)
        let reason = r.lines.first { $0.id == "revenue" }?.businesses.first { $0.id == id }?.reason
        XCTAssertNotNil(reason)
        XCTAssertTrue(reason?.hasPrefix("6 customers left the") == true, reason ?? "")
        e.update { s, _, _ in s.transient.dayFacts[id]?.stockLost = 3 }
        let sold = e.dayReport(from: before, fresh: out.newMessages)
        XCTAssertTrue(sold.lines.first { $0.id == "revenue" }?.businesses.first { $0.id == id }?.reason?.contains("sold out") == true)
    }

    func testADayWithNoLostCustomersHasNoReasonLine() throws {
        var (e, id) = try cafeEngine()
        let before = e
        let out = e.nextDay()
        e.update { s, _, _ in s.transient.dayFacts[id]?.leaving = 0; s.transient.dayFacts[id]?.stockLost = 0 }
        let r = e.dayReport(from: before, fresh: out.newMessages)
        XCTAssertTrue(r.lines.flatMap(\.businesses).allSatisfy { $0.reason == nil })
    }

    func testTheReportNamesTheWeekdayOfTheDayPlayed() throws {
        var (e, _) = try cafeEngine()
        let before = e
        let out = e.nextDay()
        let r = e.dayReport(from: before, fresh: out.newMessages)
        XCTAssertEqual(r.weekdayDate, "Tuesday 6 Oct")
    }

    func testTheLastSevenDayProfitsAreKeptAndEndWithToday() throws {
        var (e, _) = try cafeEngine()
        var played: [Double] = []
        for _ in 0..<10 {
            let before = e
            let out = e.nextDay()
            let r = e.dayReportKept(from: before, fresh: out.newMessages)
            played.append(r.profit)
            XCTAssertEqual(r.recentProfits.count, min(played.count, GameEngine.recentDays))
            XCTAssertEqual(e.recentDayProfits, r.recentProfits)
            for (kept, real) in zip(r.recentProfits, played.suffix(GameEngine.recentDays)) { XCTAssertEqual(kept, real, accuracy: 0.001) }
        }
    }

    func testAGameSavedWithoutDayProfitsStartsWithTodayOnly() throws {
        var (e, _) = try cafeEngine()
        for _ in 0..<3 { e.nextDay() }
        let before = e
        let out = e.nextDay()
        let r = e.dayReportKept(from: before, fresh: out.newMessages)
        XCTAssertEqual(r.recentProfits.count, 1)
    }

    func testLostCustomersAreValuedAtTheAveragePriceSoldThatDay() throws {
        var (e, id) = try cafeEngine()
        var before = e
        var out = e.nextDay()
        var r = e.dayReport(from: before, fresh: out.newMessages)
        for _ in 0..<7 where (r.companies.first { $0.id == id }?.units ?? 0) == 0 {
            before = e
            out = e.nextDay()
            r = e.dayReport(from: before, fresh: out.newMessages)
        }
        let co = try XCTUnwrap(r.companies.first { $0.id == id })
        XCTAssertGreaterThan(co.units, 0)
        e.update { s, _, _ in s.transient.dayFacts[id]?.stockLost = 4; s.transient.dayFacts[id]?.leaving = 0 }
        let lost = try XCTUnwrap(e.dayReport(from: before, fresh: out.newMessages).missed.first { $0.id == id })
        XCTAssertEqual(try XCTUnwrap(lost.missedSales), 4 * co.sales / Double(co.units), accuracy: 0.01)
        XCTAssertTrue(lost.text.contains("sold out"))
        e.update { s, _, _ in s.transient.dayFacts[id]?.stockLost = 0 }
        XCTAssertTrue(e.dayReport(from: before, fresh: out.newMessages).missed.isEmpty)
    }

    func testAnOpenDecisionIsTheNextStepAndIsDecidedFromTheReport() throws {
        var (e, id) = try cafeEngine()
        e.update { s, _, _ in
            s.addMessage(kind: "decision", from: "Maria", title: "Weekend shift?", body: "Two regulars asked. It adds a wage.", companyID: id, status: "open",
                         options: [.option("No", ""), .option("Yes", "")], expiresWeek: s.week + 2, route: .decision)
        }
        let step = try XCTUnwrap(e.dayNextStep())
        guard case .openMessage = step.action else { return XCTFail("the step opens a message") }
        XCTAssertEqual(step.buttonTitle, "Decide")
    }

    func testWithNothingElseWaitingTheNextStepIsTheCurrentGoal() throws {
        var e = try ScenarioTests.engine()
        _ = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            if s.rest["ldr"] == nil { PlayerGoals.startLadder(&s) }
            s.messages.removeAll()
            for i in s.companies.indices where s.companies[i].status == .setup { s.companies[i].status = .open }
        }
        XCTAssertTrue(e.suggestions(limit: 8).allSatisfy { $0.tone == .neutral }, "nothing else is waiting: \(e.suggestions(limit: 8).map(\.title))")
        let goal = try XCTUnwrap(PlayerGoals.currentLadderGoal(e.state))
        let step = try XCTUnwrap(e.dayNextStep())
        XCTAssertEqual(step.title, goal.title)
        XCTAssertEqual(step.action, .openGoal(goal.link))
        XCTAssertFalse(step.buttonTitle.isEmpty)
    }
}
