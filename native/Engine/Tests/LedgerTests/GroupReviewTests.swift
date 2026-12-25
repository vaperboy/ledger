import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation
import SaveSystem

final class GroupReviewTests: XCTestCase {
    func newEngine(seed: Int = 4242) throws -> GameEngine { try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed) }

    func startCompany(_ e: inout GameEngine, trade: String, fund: Double = 0) throws {
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6 + fund)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        XCTAssertNotEqual(id, 0)
    }

    func twoCompanyGame() throws -> GameEngine {
        var e = try newEngine()
        try startCompany(&e, trade: "cafe", fund: 3_000_000)
        try startCompany(&e, trade: "gym", fund: 6_000_000)
        return e
    }

    func answerPayroll(_ e: inout GameEngine) { for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) } }

    @discardableResult
    func play(_ e: inout GameEngine, toWeek week: Int, onDay: (inout GameEngine) -> Void = { _ in }) -> [Int] {
        var offers: [Int] = []
        var seen = false
        while e.state.week < week && !e.state.isGameOver {
            e.nextDay(); answerPayroll(&e)
            let has = e.state.rest["qrv"]?["offer"].isNull == false
            if has && !seen { offers.append(e.state.week - 1) }
            seen = has
            onDay(&e)
            if (e.state.rest["qrv"]?["offer"].isNull ?? true) { seen = false }
        }
        return offers
    }

    func testNothingForABrandNewPlayerWithOneCompany() throws {
        var e = try newEngine()
        try startCompany(&e, trade: "cafe", fund: 3_000_000)
        let offers = play(&e, toWeek: 27)
        XCTAssertTrue(offers.isEmpty)
        XCTAssertNil(e.reviewOffer)
        XCTAssertTrue(e.reviewHistory.isEmpty)
    }

    func testRuleIsAFirstYearPlayed() throws {
        var e = try newEngine()
        XCTAssertFalse(Gates.reviewOpen(e.state))
        e.update { s, _, _ in s.week = 51 }
        XCTAssertFalse(Gates.reviewOpen(e.state))
        e.update { s, _, _ in s.week = 52 }
        XCTAssertTrue(Gates.reviewOpen(e.state))
        e.update { s, _, _ in s.week = 3 }
        try startCompany(&e, trade: "cafe")
        try startCompany(&e, trade: "gym")
        XCTAssertFalse(Gates.reviewOpen(e.state))
    }

    func testReviewsComeOnlyAtQuarterEndsAndTargetsAreGradedAtTheNext() throws {
        var e = try twoCompanyGame()
        var chosen: [String] = []
        var creditAtSet: Double = 0
        let offers = play(&e, toWeek: 91) { e in
            guard let o = e.reviewOffer else { return }
            let kinds = Array(o.options.prefix(2).map { $0.kind })
            let r = e.setReviewTargets(kinds)
            XCTAssertNotNil(r)
            chosen.append(o.label)
            creditAtSet = e.state.credit
            XCTAssertNil(e.reviewOffer)
        }
        XCTAssertGreaterThanOrEqual(offers.count, 2, "two quarters after the first year")
        for w in offers { XCTAssertTrue(GameCalendar.isMonthEnd(week: w) && GameCalendar.month(week: w) % 3 == 2, "week \(w) is not a quarter end") }
        XCTAssertEqual(chosen.first, "Oct to Dec 2027")
        XCTAssertGreaterThan(offers[0], 52, "the first review comes after the first full year")
        let h = e.reviewHistory
        XCTAssertFalse(h.isEmpty)
        let first = h[0]
        XCTAssertEqual(first.label, "Jan to Mar 2028")
        XCTAssertEqual(first.targets.count, 2)
        XCTAssertNotNil(first.grade)
        XCTAssertTrue(first.targets.allSatisfy { $0.grade != nil && $0.result != nil })
        _ = creditAtSet
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-review-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try SaveStore(directory: dir)
        try store.save(e.state, summary: store.summary(of: e.state, trades: e.data.catalog))
        let loaded = try store.load()
        let (data, events, marketing) = try GameEngine.loadResources()
        let b = GameEngine(state: loaded, data: data, events: events, marketing: marketing)
        XCTAssertEqual(b.reviewHistory, e.reviewHistory)
        XCTAssertEqual(b.reviewTargets, e.reviewTargets)
    }

    func testNotNowKeepsTheReviewForAWeekAndSkippingGradesNothing() throws {
        var e = try twoCompanyGame()
        var deferred = false, skipped = false
        play(&e, toWeek: 80) { e in
            guard let o = e.reviewOffer else { return }
            if !deferred {
                deferred = true
                let week = e.state.week
                e.deferReview()
                XCTAssertNil(e.reviewOffer)
                XCTAssertEqual(GroupReview.load(e.state).offer?.deferUntil, week + 1)
            } else if !skipped {
                skipped = true
                _ = o
                e.skipReview()
            }
        }
        XCTAssertTrue(deferred && skipped)
        XCTAssertTrue(e.reviewHistory.isEmpty, "no targets were set, so nothing was graded")
        XCTAssertTrue(e.reviewTargets.isEmpty)
    }

    func testGradeRules() {
        var t = ReviewTarget(kind: .sales)
        t.goal = 100; t.stretch = 108
        XCTAssertEqual(t.grade(for: 99.9), .missed)
        XCTAssertEqual(t.grade(for: 100), .met)
        XCTAssertEqual(t.grade(for: 108), .beat)
        var c = ReviewTarget(kind: .costs)
        c.goal = 0.80; c.stretch = 0.75
        XCTAssertEqual(c.grade(for: 0.81), .missed)
        XCTAssertEqual(c.grade(for: 0.80), .met)
        XCTAssertEqual(c.grade(for: 0.74), .beat)
        XCTAssertEqual(ReviewGrade.from(score: 0), .missed)
        XCTAssertEqual(ReviewGrade.from(score: 0.5), .met)
        XCTAssertEqual(ReviewGrade.from(score: 1.0), .met)
        XCTAssertEqual(ReviewGrade.from(score: 1.5), .beat)
        XCTAssertEqual(ReviewGrade.from(score: 2), .beat)
    }

    func testConsequenceIsMildAndHasNoSpiral() throws {
        let e = try twoCompanyGame()
        var s = e.state
        let cur = e.homeCurrency
        var t = ReviewTarget(kind: .sales); t.goal = 1_000_000_000; t.stretch = 2_000_000_000
        let act = ActiveTargets(label: "Q", endMonth: 0, targets: [t])
        var f = QuarterFigures(); f.sales = 10
        s.credit = 60
        let miss = GroupReview.grade(&s, active: act, f: f, cur: cur)
        XCTAssertEqual(miss.grade, .missed)
        XCTAssertEqual(s.credit, 59)
        s.credit = 40
        _ = GroupReview.grade(&s, active: act, f: f, cur: cur)
        XCTAssertEqual(s.credit, 40, "a low score is not pushed lower by a miss")
        var easy = ReviewTarget(kind: .sales); easy.goal = 1; easy.stretch = 5
        s.credit = 60
        XCTAssertEqual(GroupReview.grade(&s, active: ActiveTargets(label: "Q", endMonth: 0, targets: [easy]), f: f, cur: cur).grade, .beat)
        XCTAssertEqual(s.credit, 62)
        s.credit = 99.5
        _ = GroupReview.grade(&s, active: ActiveTargets(label: "Q", endMonth: 0, targets: [easy]), f: f, cur: cur)
        XCTAssertEqual(s.credit, 100)
    }

    func testTargetsAreDerivedFromTheBooks() throws {
        let cur = try newEngine().homeCurrency
        var f = QuarterFigures()
        f.sales = 120_000; f.costs = 90_000; f.cashEnd = 55_000; f.staff = 10
        let o = GroupReview.options(f, cur: cur)
        XCTAssertEqual(Set(o.map { $0.kind }), Set(TargetKind.allCases))
        let sales = o.first { $0.kind == .sales }!
        XCTAssertEqual(sales.goal, 124_000, accuracy: 1)
        XCTAssertEqual(sales.stretch, 130_000, accuracy: 1)
        let cash = o.first { $0.kind == .cash }!
        XCTAssertEqual(cash.goal, 55_000, accuracy: 1)
        let hire = o.first { $0.kind == .hire }!
        XCTAssertEqual(hire.goal, 11)
        XCTAssertEqual(hire.stretch, 12)
        let costs = o.first { $0.kind == .costs }!
        XCTAssertEqual(costs.start, 0.75, accuracy: 0.0001)
        XCTAssertEqual(costs.goal, 0.73, accuracy: 0.0011)
        f.sales = 0
        XCTAssertEqual(Set(GroupReview.options(f, cur: cur).map { $0.kind }), [.cash, .hire])
    }
}
