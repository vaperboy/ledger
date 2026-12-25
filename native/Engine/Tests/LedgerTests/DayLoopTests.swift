import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class DayLoopTests: XCTestCase {
    private func world(_ seed: Int, trade: String = "cafe", manager: Bool = false, companies: Int = 1, authority: Authority = .withinBudget) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed, computerPlayers: .full)
        var ids: [Int] = []
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            for n in 0..<companies {
                guard case .success(let id) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) else { continue }
                ids.append(id)
                Payments.injectCash(&s, companyID: id, amount: 300_000)
                _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
                if let i = s.companyIndex(id) { _ = OpeningChecklist.open(&s, companyIndex: i, data: data) }
                if manager && n == 0, let co = s.company(id), let bd = data.catalog[co.type] {
                    for _ in 0..<4 {
                        let c = ManagerModel.generateCandidate(company: co, type: bd.managerType, state: &s, data: data)
                        if ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.4, data: data) == .ok { break }
                    }
                    ManagerModel.setAuthority(&s, companyID: id, authority: authority)
                }
            }
        }
        guard ids.count == companies else { throw SetupFailure("no company") }
        if manager { guard e.state.company(ids[0])?.managerID != nil else { throw SetupFailure("no manager hired") } }
        e.ensureDayCard()
        return (e, ids)
    }

    private func cards(_ e: GameEngine) -> [Message] {
        e.state.messages.filter { $0.status == "open" && $0.actionID == DayMoves.action }
    }

    @discardableResult
    private func answerCard(_ e: inout GameEngine, option: Int) throws -> DecisionAnswer {
        let card = try XCTUnwrap(e.dayCard)
        return e.answerDecision(messageID: card.id, option: option)
    }

    private func playDay(_ e: inout GameEngine, option: Int = 0) throws -> DayLoopResult {
        try answerCard(&e, option: option)
        e.nextDay()
        return try XCTUnwrap(e.dayResult)
    }

    func testTheCardWaitsForTheAnswerAndNeverLapses() throws {
        var (e, _) = try world(3)
        let card = try XCTUnwrap(e.dayCard)
        XCTAssertEqual(card.kind, "ask")
        XCTAssertEqual(card.actionID, DayMoves.action)
        XCTAssertNil(card.expiresWeek)
        XCTAssertGreaterThanOrEqual(card.options.count, 2)
        XCTAssertLessThanOrEqual(card.options.count, 3)
        for _ in 0..<30 { e.nextDay() }
        XCTAssertEqual(cards(e).map { $0.id }, [card.id], "the same single card is still waiting after 30 days")
        XCTAssertEqual(e.daysPlayed, 0)
    }

    func testThereIsNeverASecondCard() throws {
        var (e, _) = try world(4)
        e.ensureDayCard()
        e.ensureDayCard()
        XCTAssertEqual(cards(e).count, 1)
        for _ in 0..<5 {
            e.nextDay()
            XCTAssertLessThanOrEqual(cards(e).count, 1)
        }
    }

    func testAnAnswerMakesTheNextCardAndNoCardMeansNoCompany() throws {
        var (e, _) = try world(5)
        let first = try XCTUnwrap(e.dayCard).id
        _ = try playDay(&e)
        XCTAssertNil(e.dayCard, "the manager waits before speaking again")
        for _ in 0..<21 where e.dayCard == nil { e.nextDay() }
        let second = try XCTUnwrap(e.dayCard)
        XCTAssertNotEqual(second.id, first)
        XCTAssertEqual(cards(e).count, 1)
        XCTAssertTrue(e.state.messages.filter { $0.actionID == DayMoves.action }.count == 1, "answered cards leave the Inbox")
        var empty = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 5)
        empty.ensureDayCard()
        empty.nextDay()
        XCTAssertNil(empty.dayCard)
    }

    func testAnAnswerQueuesTheMoveAndTheNextDayPlaysIt() throws {
        var (e, _) = try world(6)
        let card = try XCTUnwrap(e.dayCard)
        let answer = try answerCard(&e, option: 0)
        XCTAssertTrue(answer.applied)
        XCTAssertEqual(answer.lines.count, 1)
        XCTAssertEqual(DayLoop.pending(e.state).values.filter { $0.move != nil }.count, 1)
        XCTAssertTrue(cards(e).isEmpty)
        let xpBefore = LevelCurve.xp(e.state)
        e.nextDay()
        let result = try XCTUnwrap(e.dayResult)
        XCTAssertTrue(result.played)
        XCTAssertEqual(e.daysPlayed, 1)
        XCTAssertEqual(result.effects.count, 1)
        XCTAssertEqual(result.xp, DayLoop.dayXP)
        XCTAssertGreaterThanOrEqual(LevelCurve.xp(e.state) - xpBefore, DayLoop.dayXP)
        XCTAssertTrue(result.effects[0].line.hasPrefix(result.effects[0].move + ":"), result.effects[0].line)
        XCTAssertNotEqual(card.id, e.dayCard?.id)
        XCTAssertTrue(DayLoop.pending(e.state).values.allSatisfy { $0.move == nil })
    }

    private func organicCustomers(_ result: DayLoopResult) -> Int {
        var visit = 0
        for drop in result.drops { if case .customer(let v) = drop { visit = v.customers } }
        return result.customers - visit
    }

    func testEveryOptionShowsItsOwnMeasuredEffect() throws {
        var distinct = 0
        var measured = 0
        var total = 0
        for (seed, trade) in [(11, "cafe"), (12, "barber"), (13, "bakery"), (14, "cleaning"), (15, "boutique"), (16, "foodtruck")] {
            let (e, _) = try world(seed, trade: trade)
            guard let card = e.dayCard else { continue }
            var lines: Set<String> = []
            for option in card.options.indices {
                var copy = e
                let result = try playDay(&copy, option: option)
                let effect = try XCTUnwrap(result.effects.first)
                let changed = effect.customers != 0 || abs(effect.money) >= 1 || effect.soldOutAvoided
                if !changed && organicCustomers(result) == 0 { continue }
                total += 1
                lines.insert(effect.line)
                if changed { measured += 1 }
                XCTAssertFalse(effect.line.isEmpty)
            }
            if lines.count == card.options.count { distinct += 1 }
        }
        XCTAssertGreaterThan(total, 6)
        XCTAssertEqual(measured, total, "no answer is a decoration: each changes customers or money")
        XCTAssertGreaterThanOrEqual(distinct, 4, "options of one card give different results")
    }

    func testEveryOptionNamesItsExpectedEffectOnTheCard() throws {
        var checked = 0
        for (seed, trade) in [(11, "cafe"), (12, "barber"), (13, "bakery"), (14, "cleaning"), (15, "boutique"), (16, "foodtruck")] {
            let (e, _) = try world(seed, trade: trade)
            guard let card = e.dayCard else { continue }
            for option in card.options {
                let detail = option["d"].string
                XCTAssertTrue(detail.hasPrefix("About "), detail)
                XCTAssertTrue(detail.contains("customer") || detail.contains("profit") || detail.contains("no change"), detail)
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 6)
    }

    func testTheEffectIsTheExactDifferenceToTheUnansweredDay() throws {
        var checked = 0
        for seed in 20..<32 {
            let (e, _) = try world(seed)
            guard let card = e.dayCard else { continue }
            for option in card.options.indices {
                var answered = e
                var idle = e
                let played = try playDay(&answered, option: option)
                idle.nextDay()
                let base = try XCTUnwrap(idle.dayResult)
                guard played.visit == nil, let effect = played.effects.first else { continue }
                XCTAssertFalse(base.played)
                XCTAssertEqual(played.customers - base.customers, effect.customers, "seed \(seed) option \(option)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 12)
    }

    func testTheLineNamesTheNumbers() throws {
        var lines: [String] = []
        for seed in 40..<48 {
            let (e, _) = try world(seed)
            guard let card = e.dayCard else { continue }
            for option in card.options.indices {
                var copy = e
                lines.append(try XCTUnwrap(try playDay(&copy, option: option).effects.first).line)
            }
        }
        XCTAssertFalse(lines.isEmpty)
        for l in lines {
            XCTAssertNotNil(l.range(of: "^[A-Za-z ]+: (no change|no sell-out|[+\u{2212}]\\d+ customers?|[+\u{2212}]\\S*\\d)", options: .regularExpression), l)
        }
        XCTAssertTrue(lines.contains { $0.contains("customer") })
    }

    func testTheLineFormatsTheTwoShapesTheDesignNames() throws {
        let cur = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 1).homeCurrency
        XCTAssertEqual(DayLoop.line(move: "Price cut", by: "", customers: 18, money: 0, soldOutAvoided: false, currency: cur), "Price cut: +18 customers")
        let stock = DayLoop.line(move: "Extra stock", by: "", customers: 3, money: 240, soldOutAvoided: true, currency: cur)
        XCTAssertTrue(stock.hasPrefix("Extra stock: no sell-out, +"), stock)
        XCTAssertTrue(stock.contains("+\u{00A3}"), stock)
        let managed = DayLoop.line(move: "Flyers", by: "Sam", customers: -4, money: -12, soldOutAvoided: false, currency: cur)
        XCTAssertTrue(managed.hasPrefix("Sam ran flyers: \u{2212}4 customers, "), managed)
        XCTAssertEqual(DayLoop.line(move: "Open late", by: "", customers: 0, money: 0, soldOutAvoided: false, currency: cur), "Open late: no change")
    }

    func testTheBestMoveByExpectationEarnsMoreThanTheWorstOverManyDays() throws {
        var topTotal = 0.0
        var bottomTotal = 0.0
        var days = 0
        for seed in 50..<250 {
            let (e, ids) = try world(seed)
            guard let card = e.dayCard, let co = e.state.company(ids[0]), let bd = e.data.catalog[co.type],
                  let o = DailyTrade.outlook(e.state, co, bd, data: e.data, fromToday: false) else { continue }
            let order = card.value("data")["moves"].array.compactMap { DayMove(rawValue: $0.string) }
            guard order.count == card.options.count, order.count >= 2 else { continue }
            let scores = order.map { DayMoves.expectedGross($0, o) }
            guard let hi = scores.indices.max(by: { scores[$0] < scores[$1] }), let lo = scores.indices.min(by: { scores[$0] < scores[$1] }), hi != lo else { continue }
            var a = e
            var b = e
            topTotal += try XCTUnwrap(try playDay(&a, option: hi).effects.first).money
            bottomTotal += try XCTUnwrap(try playDay(&b, option: lo).effects.first).money
            days += 1
        }
        XCTAssertGreaterThan(days, 20)
        XCTAssertGreaterThan(topTotal, bottomTotal, "top \(topTotal) bottom \(bottomTotal)")
    }

    private func outlook(arrivals: Double, shelf: Double? = nil, goods: Bool = false, capacity: Double? = nil, demand: Double) -> DayOutlook {
        DayOutlook(daysAhead: 0, arrivals: arrivals, carried: 0, shelf: shelf, stockFactor: 1, price: 50, unitCost: 20, goods: goods,
                   weeklyCapacity: capacity, carry: 0, used: 0, cumulative: 0, tradingDays: 7, demand: demand)
    }

    func testThePairFollowsTheDaysSituation() {
        let low = outlook(arrivals: 40, shelf: 10, goods: true, demand: 280)
        XCTAssertEqual(DaySituation.of(low), .lowStock)
        XCTAssertTrue(DayMoves.pair(low).contains(.extraStock), "\(DayMoves.pair(low))")
        let busy = outlook(arrivals: 60, capacity: 300, demand: 420)
        XCTAssertEqual(DaySituation.of(busy), .busy)
        XCTAssertFalse(Set(DayMoves.pair(busy)).isDisjoint(with: [.extraShift, .openLate]), "\(DayMoves.pair(busy))")
        let strong = outlook(arrivals: 60, demand: 280)
        XCTAssertEqual(DaySituation.of(strong), .strong)
        XCTAssertTrue(DayMoves.pair(strong).contains(.priceRise), "\(DayMoves.pair(strong))")
        let quiet = outlook(arrivals: 25, demand: 280)
        XCTAssertEqual(DaySituation.of(quiet), .quiet)
        XCTAssertEqual(Set(DayMoves.pair(quiet)), [.flyers, .priceCut])
        for o in [low, busy, strong, quiet] {
            let first = DayMoves.pair(o)
            XCTAssertEqual(first.count, 2)
            let next = DayMoves.pair(o, last: Set(first))
            XCTAssertEqual(next.count, 2)
            XCTAssertNotEqual(Set(next), Set(first), "the same day twice still changes the pair")
        }
    }

    func testCardsChangeTheirPairFromOneCardToTheNext() throws {
        for (seed, trade) in [(13, "bakery"), (11, "cafe"), (12, "barber")] {
            var (e, _) = try world(seed, trade: trade)
            var pairs: [Set<String>] = []
            for _ in 0..<40 {
                if let card = e.dayCard {
                    pairs.append(Set(card.value("data")["moves"].array.map { $0.string }))
                    XCTAssertEqual(card.options.count, 2)
                    _ = e.answerDecision(messageID: card.id, option: 0)
                }
                e.nextDay()
            }
            XCTAssertGreaterThanOrEqual(pairs.count, 4, trade)
            for k in pairs.indices.dropFirst() { XCTAssertNotEqual(pairs[k], pairs[k - 1], "\(trade) card \(k)") }
            XCTAssertGreaterThanOrEqual(Set(pairs).count, 3, "\(trade): \(pairs)")
            XCTAssertTrue(pairs.contains { $0 != ["flyers", "priceCut"] }, trade)
        }
    }

    func testOneCustomerIsSingular() throws {
        XCTAssertEqual(DayMoves.customers(1, more: true), "1 more customer")
        XCTAssertEqual(DayMoves.customers(3, more: true), "3 more customers")
        XCTAssertEqual(DayMoves.customers(1, more: false), "1 fewer customer")
        let cur = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 1).homeCurrency
        XCTAssertEqual(DayLoop.line(move: "Flyers", by: "", customers: 1, money: 0, soldOutAvoided: false, currency: cur), "Flyers: +1 customer")
        for (seed, trade) in [(11, "cafe"), (12, "barber"), (13, "bakery"), (14, "cleaning")] {
            let (e, _) = try world(seed, trade: trade)
            guard let card = e.dayCard else { continue }
            for option in card.options {
                XCTAssertNil(option["d"].string.range(of: "\\+\\d+ customer|\\b1 (more|fewer) customers", options: .regularExpression), option["d"].string)
            }
            XCTAssertNil(card.body.range(of: "\\b1 customers", options: .regularExpression), card.body)
        }
    }

    func testEveryMoveCostsSomethingReal() {
        let o = DayOutlook(daysAhead: 0, arrivals: 40, carried: 0, shelf: 30, stockFactor: 1, price: 50, unitCost: 20, goods: true,
                           weeklyCapacity: 300, carry: 0, used: 0, cumulative: 0, tradingDays: 7)
        for m in DayMove.allCases {
            let l = m.lasting
            let paysNow: Bool = m.cost(o) > 0
            let marginOrName: Bool = m.mods(o).priceFactor < 1 || l.reputation < 0 || l.quality < 0
            XCTAssertTrue(paysNow || marginOrName, "\(m) is free")
        }
    }

    func testQualityIsHighestWhenTheBestOptionIsChosen() throws {
        var checked = 0
        for seed in 80..<92 {
            let (e, _) = try world(seed)
            guard let card = e.dayCard, card.options.count >= 2 else { continue }
            var results: [(money: Double, quality: Double)] = []
            for option in card.options.indices {
                var copy = e
                let r = try playDay(&copy, option: option)
                XCTAssertTrue((0...1).contains(r.quality))
                if let fx = r.effects.first { results.append((fx.money, r.quality)) }
            }
            guard let best = results.max(by: { $0.money < $1.money }), let worst = results.min(by: { $0.money < $1.money }), best.money > worst.money else { continue }
            XCTAssertGreaterThan(best.quality, worst.quality, "seed \(seed)")
            checked += 1
        }
        XCTAssertGreaterThan(checked, 6)
    }

    func testTheQualityFormulaWeighsTheChoiceOverTheCrowd() {
        XCTAssertEqual(DayLoop.quality(skill: 1, fill: 1), 1, accuracy: 1e-9)
        XCTAssertEqual(DayLoop.quality(skill: 0, fill: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(DayLoop.quality(skill: 1, fill: 0), 0.7, accuracy: 1e-9)
        XCTAssertEqual(DayLoop.quality(skill: 0, fill: 1), 0.3, accuracy: 1e-9)
        XCTAssertEqual(DayLoop.quality(skill: 4, fill: -2), 0.7, accuracy: 1e-9)
    }

    func testAnOwnerRunCompanyGetsTheCardAndNoOneAnswersForIt() throws {
        var (e, _) = try world(7)
        XCTAssertNotNil(e.dayCard)
        for _ in 0..<10 { e.nextDay() }
        XCTAssertEqual(e.daysPlayed, 0)
        XCTAssertTrue(DayLoop.pending(e.state).isEmpty)
    }

    func testAManagerAnswersForADelegatedCompanyAndIsNamed() throws {
        var (e, ids) = try world(8, manager: true)
        let manager = try XCTUnwrap(e.state.company(ids[0])?.managerID.flatMap { e.state.people[$0]?.name })
        XCTAssertNil(e.dayCard, "a delegated company needs no card")
        var named = 0
        for _ in 0..<40 {
            e.nextDay()
            XCTAssertNil(e.dayCard)
            if let fx = e.dayResult?.effects.first {
                XCTAssertEqual(fx.by, manager)
                XCTAssertTrue(fx.line.hasPrefix(manager + " ran "), fx.line)
                named += 1
            }
        }
        XCTAssertGreaterThanOrEqual(named, 8)
        XCTAssertEqual(e.daysPlayed, named)
    }

    func testAManagerWhoAsksFirstLeavesTheDailyCardWithYou() throws {
        var (e, ids) = try world(8, manager: true, authority: .asksFirst)
        XCTAssertEqual(try XCTUnwrap(e.dayCard).companyID, ids[0])
        let result = try playDay(&e)
        XCTAssertEqual(result.effects.map { $0.companyID }, [ids[0]])
        XCTAssertEqual(result.effects.map { $0.by }, [""], "your pick, not the manager's")
        var asked = 0
        for _ in 0..<60 where asked < 3 {
            e.nextDay()
            guard let card = e.dayCard else { continue }
            XCTAssertNil(DayLoop.pending(e.state)[ids[0]]?.move, "the manager waits for your answer on the day they ask")
            _ = e.answerDecision(messageID: card.id, option: 0)
            asked += 1
        }
        XCTAssertEqual(asked, 3, "the card keeps coming")
    }

    func testOnlyTheOwnerRunCompanyGetsACardWhenTheOtherIsDelegated() throws {
        var (e, ids) = try world(9, manager: true, companies: 2)
        XCTAssertEqual(try XCTUnwrap(e.dayCard).companyID, ids[1])
        let result = try playDay(&e)
        XCTAssertEqual(Set(result.effects.map { $0.companyID }), [ids[1]], "the manager's own move plays from the next day")
        var managerPlayed = false
        for _ in 0..<30 {
            e.nextDay()
            XCTAssertLessThanOrEqual(cards(e).count, 1)
            XCTAssertTrue(cards(e).allSatisfy { $0.companyID == ids[1] })
            if e.dayResult?.effects.contains(where: { $0.companyID == ids[0] && !$0.by.isEmpty }) == true { managerPlayed = true }
            if let card = e.dayCard { _ = e.answerDecision(messageID: card.id, option: 0) }
        }
        XCTAssertTrue(managerPlayed, "the manager's own moves play on the days it chooses to act")
    }

    func testManagerSkillShowsInTheirPicks() throws {
        var best = 0
        var total = 0
        for seed in 100..<200 {
            var (e, ids) = try world(seed, manager: true)
            e.nextDay()
            guard let co = e.state.company(ids[0]), let bd = e.data.catalog[co.type],
                  let o = DailyTrade.outlook(e.state, co, bd, data: e.data, fromToday: true), let mv = DayLoop.pending(e.state)[ids[0]]?.move else { continue }
            total += 1
            if mv == DayMoves.ranked(o).first { best += 1 }
        }
        XCTAssertGreaterThan(total, 6)
        XCTAssertGreaterThan(best * 2, total, "managers pick the best move more often than not")
    }

    func testPendingDecisionCountIsOneNumberForEveryScreen() throws {
        let (e, _) = try world(3)
        XCTAssertEqual(e.pendingDecisionCount, e.needsYou.count + e.payrollAlerts().count)
        XCTAssertGreaterThanOrEqual(e.pendingDecisionCount, 1)
    }
}
