import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class DayPayoffTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        XCTAssertNotEqual(id, 0)
        return (e, id)
    }

    private func trace(sold: Double, price: Double = 10, factors: [String: Double] = [:], weather: String = "") -> DayTrace {
        var t = DayTrace()
        t.factors = factors
        t.weather = weather
        t.price = price
        t.takenPrice = price
        t.unitCost = 4
        t.sold = sold
        t.wanted = sold
        t.capacity = 500
        return t
    }

    @discardableResult
    private func play(_ e: inout GameEngine, _ id: Int, made: Double, _ t: DayTrace) -> DayReport {
        e.update { s, _, _ in
            s.day += 1
            if s.day > 6 { s.day = 0; s.week += 1 }
            var facts = GameState.DayCompanyFacts()
            facts.made = made
            facts.trace = t
            s.transient.dayFacts = [id: facts]
        }
        var report = e.dayReport(from: e, fresh: [])
        report.profit = made
        e.dayPayoff(report: &report)
        return report
    }

    private func steady(_ e: inout GameEngine, _ id: Int, days: Int = 5) {
        for i in 0..<days {
            play(&e, id, made: 600 + Double(i % 2) * 4, trace(sold: 100, factors: ["weather": 1, "marketing": 1]))
        }
    }

    func testTheHeadlineNamesTheLargestProvenCauseAndItsAmount() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        let r = play(&e, id, made: 312, trace(sold: 52, factors: ["weather": 0.8, "marketing": 0.65], weather: "rain"))
        let why = try XCTUnwrap(r.why)
        XCTAssertEqual(why.section, "marketing")
        XCTAssertEqual(why.companyID, id)
        XCTAssertTrue(why.text.hasPrefix("Slow day, because "), why.text)
        XCTAssertTrue(why.text.contains("because fewer people remember your adverts"), why.text)
        XCTAssertLessThan(try XCTUnwrap(why.amount), 0)
        XCTAssertFalse(why.text.contains(e.homeCurrency.change(try XCTUnwrap(why.amount))), why.text)
        XCTAssertFalse(why.text.contains(e.homeCurrency.change(312)), why.text)
    }

    func testARainySlowDayBlamesTheRain() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        let r = play(&e, id, made: 360, trace(sold: 60, factors: ["weather": 0.6, "marketing": 1], weather: "rain"))
        XCTAssertEqual(r.why?.section, "results")
        XCTAssertEqual(r.why?.amount ?? 0, -240, accuracy: 1)
        XCTAssertTrue(r.why?.text.contains("because it rained") ?? false, r.why?.text ?? "")
        XCTAssertNil(r.win)
    }

    func testANormalDayNamesNoCause() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        let r = play(&e, id, made: 603, trace(sold: 100, factors: ["weather": 1.01, "marketing": 1], weather: "sun"))
        XCTAssertEqual(r.why?.text, "A normal day.")
        XCTAssertNil(r.why?.amount)
        XCTAssertNil(r.why?.section)
    }

    func testNoCauseThatPointsTheOtherWayIsNamed() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        let r = play(&e, id, made: 300, trace(sold: 130, factors: ["weather": 1.3, "marketing": 1], weather: "sun"))
        XCTAssertNil(r.why?.amount)
        XCTAssertFalse(r.why?.text.contains("because") ?? true, r.why?.text ?? "")
    }

    func testThereIsNoHeadlineBeforeThereIsSomethingToCompareWith() throws {
        var (e, id) = try cafe()
        XCTAssertNil(play(&e, id, made: 600, trace(sold: 100)).why)
    }

    private func line(_ id: String, _ amount: Double) -> DayReportLine {
        DayReportLine(id: id, label: id, amount: amount, countsInResult: true, businesses: [])
    }

    private func report(_ e: GameEngine, profit: Double, _ lines: [DayReportLine]) -> DayReport {
        var r = e.dayReport(from: e, fresh: [])
        r.profit = profit
        r.lines = lines
        return r
    }

    func testALossWithNoHistoryNamesItsBiggestBill() throws {
        var (e, _) = try cafe()
        var r = report(e, profit: -3153, [line("revenue", 600), line("wages", -671), line("other", -2733)])
        e.dayPayoff(report: &r)
        XCTAssertEqual(r.why?.text, "You lost money: running costs were the biggest bill.")
    }

    func testALossOnANormalDayIsNeverCalledNormal() throws {
        var (e, id) = try cafe()
        for i in 0..<5 { play(&e, id, made: -100 - Double(i % 2), trace(sold: 10)) }
        e.update { s, _, _ in
            s.day = (s.day + 1) % 7
            var facts = GameState.DayCompanyFacts()
            facts.made = -101
            s.transient.dayFacts = [id: facts]
        }
        var r = report(e, profit: -101, [line("rent", -101)])
        e.dayPayoff(report: &r)
        XCTAssertEqual(r.why?.text, "You lost money: rent was the biggest bill.")
    }

    private func changePrice(_ e: inout GameEngine, _ id: Int) {
        e.notePayoff(.price, companyID: id)
    }

    private func dearer(_ weather: Double = 1) -> DayTrace {
        trace(sold: 95 * weather, price: 12, factors: ["price": 0.95, "weather": weather, "marketing": 1], weather: weather == 1 ? "" : "sun")
    }

    func testAPriceChangeThatRaisedProfitIsStampedOnce() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        changePrice(&e, id)
        XCTAssertNil(play(&e, id, made: 760, dearer()).win)
        XCTAssertNil(play(&e, id, made: 760, dearer()).win)
        let third = play(&e, id, made: 760, dearer())
        let win = try XCTUnwrap(third.win)
        XCTAssertEqual(win.companyID, id)
        XCTAssertEqual(win.section, "salesMarket")
        XCTAssertEqual(win.amount, 158, accuracy: 3)
        XCTAssertEqual(win.text, "Your price change paid off: \(e.homeCurrency.change(win.amount)) a day.")
        for _ in 0..<4 { XCTAssertNil(play(&e, id, made: 760, dearer()).win) }
    }

    func testAPriceChangeThatDidNothingIsNotStamped() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        changePrice(&e, id)
        for i in 0..<7 {
            XCTAssertNil(play(&e, id, made: 600 + Double(i % 2) * 4, trace(sold: 100, factors: ["weather": 1, "marketing": 1])).win)
        }
    }

    func testSunshineIsNotCreditedToAPriceChange() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        changePrice(&e, id)
        for _ in 0..<7 {
            XCTAssertNil(play(&e, id, made: 780, trace(sold: 130, factors: ["weather": 1.3, "marketing": 1], weather: "sun")).win)
        }
    }

    func testTwoDifferentChoicesAtOnceCreditNeither() throws {
        var (e, id) = try cafe()
        steady(&e, id)
        changePrice(&e, id)
        e.notePayoff(.campaign, companyID: id, cost: 70, days: 7)
        for _ in 0..<7 { XCTAssertNil(play(&e, id, made: 760, dearer()).win) }
    }

    func testARealDayKeepsWhatItNeedsAndARealPriceChangeIsNoted() throws {
        var (e, id) = try cafe()
        for _ in 0..<10 {
            let before = e
            let out = e.nextDay()
            _ = e.dayReportKept(from: before, fresh: out.newMessages)
        }
        let kept = DayPayoff.samples(e.state, companyID: id)
        XCTAssertEqual(kept.count, DayPayoff.historyDays)
        XCTAssertTrue(kept.contains { ($0.trace?.sold ?? 0) > 0 })
        let item = try XCTUnwrap(e.salesItems(companyID: id).first)
        XCTAssertEqual(e.setItemPrice(companyID: id, itemID: item.id, price: item.price * 1.05), .applied)
        let noted = DayPayoff.store(e.state)["c"].array
        XCTAssertEqual(noted.count, 1)
        XCTAssertEqual(noted.first?["k"].string, PayoffChoice.price.rawValue)
        XCTAssertGreaterThanOrEqual(noted.first?["b"].array.count ?? 0, DayPayoff.fewestDays)
    }

    func testAnOldSaveWithoutTheNewFieldsLoadsAndWorks() throws {
        let (e, id) = try cafe()
        var saved = try JSONDecoder().decode([String: JSONValue].self, from: JSONEncoder().encode(e.state))
        saved.removeValue(forKey: DayPayoff.key)
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(saved))
        XCTAssertTrue(DayPayoff.samples(state, companyID: id).isEmpty)
    }

    private func pounds() throws -> Currency { try cafe().0.homeCurrency }

    func testTheCountdownForAStoreThatPaysBack() throws {
        let p = StorePayback.make(cost: 100_000, earned: 38_000, days: Array(repeating: 188, count: 56), currency: try pounds())
        XCTAssertEqual(p.percent, 38)
        XCTAssertEqual(p.monthsLeft, 11)
        XCTAssertEqual(p.text, "Paid back 38%, about 11 months left.")
    }

    func testTheCountdownIsHonestForAStoreThatLoses() throws {
        let cur = try pounds()
        let p = StorePayback.make(cost: 50_000, earned: -12_400, days: Array(repeating: -400, count: 31), currency: cur)
        XCTAssertNil(p.monthsLeft)
        XCTAssertEqual(p.percent, 0)
        XCTAssertEqual(p.text, "Not paying back yet: \(cur.change(-12_400)) so far.")
        let turned = StorePayback.make(cost: 50_000, earned: 5_000, days: Array(repeating: -100, count: 20), currency: cur)
        XCTAssertNil(turned.monthsLeft)
        XCTAssertEqual(turned.text, "Paid back 10%. It is losing money right now.")
    }

    func testTheCountdownWaitsForAWeekAndEndsWhenPaidBack() throws {
        let cur = try pounds()
        XCTAssertNil(StorePayback.make(cost: 100, earned: 10, days: [5, 5], currency: cur).monthsLeft)
        let done = StorePayback.make(cost: 100, earned: 150, days: [], currency: cur)
        XCTAssertEqual(done.percent, 100)
        XCTAssertFalse(done.isPaying)
    }

    func testARealOpeningIsPaidForAndEarnsItsMoneyBackDayByDay() throws {
        var (e, id) = try cafe()
        for _ in 0..<10 { _ = e.nextDay() }
        let p = try XCTUnwrap(e.companyStorePaybacks(companyID: id).first?.payback)
        XCTAssertGreaterThan(p.cost, 0)
        let kept = StorePayback.store(e.state).values.first
        XCTAssertGreaterThan(kept?["d"].array.count ?? 0, 0)
        XCTAssertEqual(p.earned, kept?["d"].array.reduce(0) { $0 + $1.double } ?? .nan, accuracy: 0.01)
    }

    func testAClosedStoreLeavesTheCountdown() throws {
        var (e, id) = try cafe()
        for _ in 0..<3 { _ = e.nextDay() }
        e.update { s, _, _ in StorePayback.open(&s, companyID: id, building: 987_654, cost: 1_000) }
        _ = e.nextDay()
        XCTAssertNil(e.storePayback(companyID: id, building: 987_654))
        XCTAssertFalse(e.companyStorePaybacks(companyID: id).isEmpty)
    }

    func testTheFirstSaleDayIsHeadlinedAsTheFirstSale() throws {
        var (e, _) = try cafe()
        var headlines: [String] = []
        for _ in 0..<10 {
            let before = e
            let out = e.nextDay()
            let report = e.dayReportKept(from: before, fresh: out.newMessages)
            if !FirstSale.happened(before.state) && FirstSale.happened(e.state) { headlines.append(report.why?.text ?? "") }
        }
        XCTAssertEqual(headlines, ["Your first sale."])
    }

    func testTheDaysOwnResultIsShownOnTheReport() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            let visit = DayVisit(kind: .press, companyID: id, company: "Bean Bar", customers: 3, money: 20, line: "Press visit: +3 customers")
            DayLoop.save(&s, DayLoopResult(week: s.week, day: s.day, played: true, customers: 3, revenue: 20, profit: 0,
                                           effects: [DayEffect(companyID: id, company: "Bean Bar", move: "Flyers", by: "", customers: 2, money: -5, soldOutAvoided: false, line: "Flyers: +2 customers")],
                                           quality: 0.5, xp: 20, drops: [.customer(visit), .gold(5, jackpot: false)]))
        }
        let lines = e.dayOwnLines()
        XCTAssertEqual(lines.map(\.id), ["move\(id)", "visit\(id)", "gold", "xp"])
        XCTAssertEqual(lines.first?.good, false)
        XCTAssertTrue(lines.last?.text.hasPrefix("+20 XP.") ?? false)
        e.update { s, _, _ in s.day += 1 }
        XCTAssertTrue(e.dayOwnLines().isEmpty)
    }
}
