import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

private extension DailyTrade.Log {
    var arrived: Double { queue + units }
}

final class DayChoiceTests: XCTestCase {
    private func world(_ seed: Int, trade: String = "cafe") throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed, computerPlayers: .full)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 300_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
            if let i = s.companyIndex(id) { _ = OpeningChecklist.open(&s, companyIndex: i, data: data) }
        }
        guard e.state.company(id) != nil else { throw SetupFailure("no company") }
        return (e, id)
    }

    private func today(_ e: GameEngine) -> Int { e.state.week * 7 + e.state.day }

    private func offers(_ e: GameEngine, id: Int, revenue: Double, tries: Int = 400) -> [DayOffer] {
        var out: [DayOffer] = []
        var probe = e
        probe.update { s, data, _ in
            for k in 0..<tries {
                var copy = s
                var r = HashedRandom("choice:\(k)")
                if let o = DayOffers.make(&copy, data: data, figures: [id: DayFigures(units: 10, revenue: revenue, gross: revenue / 2)], random: &r) { out.append(o) }
            }
        }
        return out
    }

    private func outlook(arrivals: Double, price: Double = 50, unitCost: Double = 20, typical: Double? = nil) -> DayOutlook {
        DayOutlook(daysAhead: 0, arrivals: arrivals, carried: 0, shelf: nil, stockFactor: 1, price: price, unitCost: unitCost, goods: false,
                   weeklyCapacity: nil, carry: 0, used: 0, cumulative: 0, tradingDays: 7, demand: (typical ?? arrivals) * 7)
    }

    func testARunningCheaperLeaseIsNotOfferedAgain() throws {
        var (e, id) = try world(51)
        e.update { s, _, _ in s.arrangePremises(businessID: id, squareMetres: 40, monthlyRent: 520 * 52 / 12) }
        XCTAssertTrue(offers(e, id: id, revenue: 20_000).contains { $0.kind == .cheapLease }, "a rented company is offered a cheaper lease")
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var flags: JSONValue = s.companies[i].value(CompanyKey.flags)
            flags["rent27"] = .object(["m": .number(0.75), "until": .number(Double(s.week + 10))])
            s.companies[i].set(CompanyKey.flags, flags)
        }
        XCTAssertFalse(offers(e, id: id, revenue: 20_000).contains { $0.kind == .cheapLease }, "the discount is already running")
    }

    func testAnUnansweredOfferStaysUntilItsEndDayAndThenSaysSo() throws {
        var (e, _) = try world(56)
        for _ in 0..<200 where e.dayOffer == nil { e.nextDay() }
        let offer = try XCTUnwrap(e.dayOffer)
        let arrived = today(e)
        while today(e) < arrived + 6 {
            e.nextDay()
            XCTAssertEqual(e.dayOffer, offer, "day \(today(e) - arrived): the offer is still open")
        }
        e.nextDay()
        e.nextDay()
        XCTAssertNotEqual(e.dayOffer, offer, "the offer has ended")
        XCTAssertTrue(e.state.messages.contains { $0.title.contains(offer.title) && $0.title.contains("ran out") }, "the player is told")
    }

    func testAnOfferSavedBeforeEndDaysStillLoadsAndStays() throws {
        var (e, id) = try world(55)
        e.update { s, _, _ in
            DayLoop.edit(&s) { $0["offer"] = .object(["k": "bulkOrder", "co": .number(Double(id)), "t": "Old order", "d": "d", "r": 900, "c": 400, "f": 0, "sv": 0]) }
        }
        let data = try JSONEncoder().encode(e.state)
        let loaded = try JSONDecoder().decode(GameState.self, from: data)
        e.update { s, _, _ in s = loaded }
        XCTAssertEqual(e.dayOffer?.title, "Old order")
        for _ in 0..<12 { e.nextDay() }
        XCTAssertEqual(e.dayOffer?.title, "Old order", "an offer with no end day is never taken away")
    }

    func testFlyersNeverBringMoreThanTwiceTheirCost() {
        for arrivals in [0.3, 0.9, 2, 5, 12, 60.0] {
            for price in [50.0, 800, 3_000] {
                let o = outlook(arrivals: arrivals, price: price, unitCost: price * 0.2)
                let extra: Double = DayMoves.gain(.flyers, o) + DayMove.flyers.cost(o)
                XCTAssertLessThanOrEqual(extra, 2 * DayMove.flyers.cost(o) + 0.001, "arrivals \(arrivals) price \(price): flyers bring \(extra) for \(DayMove.flyers.cost(o))")
            }
        }
    }

    func testAPriceRiseLosesCustomersAndSaysHowMuch() throws {
        let cur = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 1).homeCurrency
        let o = outlook(arrivals: 8, price: 100, unitCost: 40)
        let rise = DayMoves.forecast(DayMove.priceRise.mods(o), cost: 0, o)
        let idle = DayMoves.forecast(.none, cost: 0, o)
        XCTAssertLessThan(rise.units, idle.units, "raising the price turns some customers away")
        XCTAssertTrue(DayMove.priceRise.detail(o, cur).contains("Prices \(Figures.percent(0.04, decimals: 0)) higher"), DayMove.priceRise.detail(o, cur))
        XCTAssertTrue(DayMove.priceRise.detail(o, cur).contains("fewer"), DayMove.priceRise.detail(o, cur))
        XCTAssertTrue(DayMove.priceCut.detail(o, cur).contains("Prices \(Figures.percent(0.05, decimals: 0)) lower"), DayMove.priceCut.detail(o, cur))
    }

    func testAPriceRiseIsBookedWithFewerCustomers() throws {
        var (e, id) = try world(61)
        e.nextDay()
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let staff = e.state.staff(of: co)
        let u = DailyTrade.setup(e.state, co, bd, data: e.data)
        var base = 0.0
        var moved = 0.0
        for k in 0..<600 {
            let r = DeterministicRandom(seed: 1000 + k * 7919)
            let log = DailyTrade.newLog(for: co, week: 1)
            base += DailyTrade.simulate(co, staff: staff, bd, log, cycle: 1, day: 2, setup: u, mods: .none, random: r).log.arrived
            moved += DailyTrade.simulate(co, staff: staff, bd, log, cycle: 1, day: 2, setup: u, mods: DayMods(arrivals: -0.01), random: r).log.arrived
        }
        XCTAssertLessThan(moved, base, "a small loss of customers is booked, not rounded away")
    }

    func testAFirmServingLessThanOneCustomerADayGetsNoDayCard() {
        let o = outlook(arrivals: 0.7, price: 3_000, unitCost: 500, typical: 0.5)
        XCTAssertFalse(DayMoves.worthAsking(o), "\(DayMoves.usable(o, cash: .infinity))")
        XCTAssertTrue(DayMoves.pair(o).isEmpty)
        let good = outlook(arrivals: 0.9, price: 3_000, unitCost: 500, typical: 0.7)
        XCTAssertTrue(DayMoves.pair(good).isEmpty)
    }

    func testNoOfferWhenTheMoneyIsTooSmallToMatter() throws {
        let (e, id) = try world(57)
        XCTAssertEqual(e.state.company(id)?.lastWeekRevenue, 0)
        let small = offers(e, id: id, revenue: 40)
        XCTAssertTrue(small.filter { $0.kind == .pressStory }.isEmpty, "\(small.prefix(2))")
        XCTAssertFalse(offers(e, id: id, revenue: 40_000).isEmpty)
    }

    func testTheWeeksNewsComesAsOneListNewestFirst() throws {
        var (e, _) = try world(58)
        e.update { s, _, _ in
            s.note("Tip: something", tone: "n")
            s.note("Magnus started ads.", tone: "n")
            s.note("Pay rose in town.", tone: "n")
        }
        XCTAssertEqual(Array(e.newsThisWeek(3).map(\.text).prefix(2)), ["Pay rose in town.", "Magnus started ads."])
        XCTAssertFalse(e.newsThisWeek(3).contains { $0.text.hasPrefix("Tip: ") })
        XCTAssertLessThanOrEqual(e.newsThisWeek(3).count, 3)
    }

    func testAnOfferSaysHowLongItIsOpenAndHowToTakeIt() throws {
        var (e, _) = try world(56)
        for _ in 0..<200 where e.dayOffer == nil { e.nextDay() }
        let offer = try XCTUnwrap(e.dayOffer)
        XCTAssertEqual(e.dayOfferDaysLeft, 7)
        XCTAssertTrue(e.dayOfferArrivedToday)
        e.nextDay()
        XCTAssertEqual(e.dayOfferDaysLeft, 6)
        XCTAssertFalse(e.dayOfferArrivedToday)
        XCTAssertEqual(DayOffer.endWords(daysLeft: 6), "Open for 6 days, this one included")
        XCTAssertEqual(DayOffer.endWords(daysLeft: 1), "Last day: it ends when you press Next day")
        XCTAssertFalse(offer.acceptWords(e.homeCurrency).isEmpty)
    }
}
