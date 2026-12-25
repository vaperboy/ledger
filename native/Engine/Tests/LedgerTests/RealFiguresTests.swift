import XCTest
import GameCore
import Countries
import Finance
@testable import Simulation
@testable import Businesses

final class RealFiguresTests: XCTestCase {
    private func cafeEngine() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Jo Harper", seed: 4242)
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

    private func oldSave() throws -> GameEngine {
        let base = try GameEngine.newTestGame(countryCode: "UK", playerName: "Alex", seed: 1)
        return GameEngine(state: try Golden.state("save_cafe_week15"), data: base.data, events: base.events, marketing: base.marketing)
    }

    private func reload(_ e: GameEngine) throws -> GameEngine {
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        return GameEngine(state: state, data: e.data, events: e.events, marketing: e.marketing)
    }

    func testCustomersByHourAddUpToTheDaysCustomers() throws {
        var (e, id) = try cafeEngine()
        XCTAssertNil(e.customerHours(companyID: id), "nothing traded yet")
        var seen = 0
        var units: [Int] = []
        for _ in 0..<20 {
            e.playDaysAttended(1)
            let co = try XCTUnwrap(e.state.company(id))
            let log = DailyTrade.soldOn(co, week: e.state.week, day: e.state.day)
            if log.isNull { continue }
            let h = try XCTUnwrap(e.customerHours(companyID: id))
            units.append(Int(log["u"].double.rounded()))
            if units.count > 7 { units.removeFirst() }
            XCTAssertEqual(h.daysAgo, 0)
            XCTAssertEqual(h.served, units.last)
            XCTAssertEqual(h.lastDay.reduce(0, +), units.last)
            XCTAssertEqual((h.turnedAway ?? -1) + h.soldOut, log["x"].int)
            XCTAssertEqual(h.daysAveraged, units.count)
            XCTAssertEqual(h.average.reduce(0, +), Double(units.reduce(0, +)) / Double(units.count), accuracy: 1e-6)
            for hour in 0..<24 where hour < h.openFrom || hour >= h.openTo {
                XCTAssertEqual(h.lastDay[hour], 0)
                XCTAssertEqual(h.staffByHour[hour], 0)
            }
            seen += 1
        }
        XCTAssertGreaterThan(seen, 10)
    }

    func testPeopleWhoCouldNotBeServedAreRecorded() throws {
        let (e, id) = try cafeEngine()
        var co = try XCTUnwrap(e.state.company(id))
        var staff = e.state.staff(of: co)
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        var log = DailyTrade.Log(week: 0)
        var random = e.state.random
        let day = try XCTUnwrap((0..<7).first { DailyTrade.trades(bd, week: 0, day: $0) })
        let result = DailyTrade.tradeDay(&co, &staff, bd, &log, week: 0, day: day, demand: 2000, capacity: 70, price: 4, vat: 0, stockFactor: 1,
                                         salesRoles: e.data.catalog.tables.salesRoles, people: e.state.people, random: &random)
        let row = try XCTUnwrap(log.days[String(day)])
        XCTAssertEqual(row["u"].double, result.sold)
        XCTAssertGreaterThan(row["x"].int, 0)
        XCTAssertEqual(row["x"].double, log.queue)
    }

    func testOnlyWalkInTradesHaveHours() throws {
        let data = try GameEngine.newTestGame(countryCode: "UK", playerName: "A", seed: 1).data
        for id in ["cafe", "barber", "boutique"] { XCTAssertTrue(DailyTrade.servesWalkIns(try XCTUnwrap(data.catalog[id])), id) }
        for id in ["factory", "webshop", "courier", "law"] { XCTAssertFalse(DailyTrade.servesWalkIns(try XCTUnwrap(data.catalog[id])), id) }
    }

    func testTeamPlacesFollowTheStaffingPlan() throws {
        var (e, id) = try cafeEngine()
        XCTAssertTrue(e.setHeadcountTarget(companyID: id, role: "barista", target: 3))
        let rows = e.staffingPlan(companyID: id)
        let places = try XCTUnwrap(e.staffPlaces(companyID: id))
        XCTAssertEqual(places.total, rows.reduce(0) { $0 + $1.target })
        XCTAssertEqual(places.filled, rows.reduce(0) { $0 + min($1.filled, $1.target) })
        XCTAssertEqual(places.open.reduce(0) { $0 + $1.count }, places.total - places.filled)
        XCTAssertEqual(places.total, 3)
        XCTAssertEqual(places.open.map(\.name), ["Barista"])
        XCTAssertNil(StaffingPlan.places([]))
    }

    func testGroupNameDefaultsAndFollowsTheNameRules() throws {
        var (e, _) = try cafeEngine()
        XCTAssertEqual(e.groupName, "Harper Group")
        XCTAssertFalse(e.hasOwnGroupName)
        XCTAssertEqual(GroupNaming.defaultName(playerName: ""), "My Group")
        XCTAssertEqual(GroupNaming.defaultName(playerName: "A Featherstonehaughwellington").count, GroupNaming.maxLength)
        for bad in ["a", String(repeating: "a", count: 25), "Admin Holdings", "S h i t Co", "www.shop", "<b>"] {
            XCTAssertNotNil(GroupNaming.problem(with: bad), bad)
            if case .refused = e.setGroupName(bad) {} else { XCTFail(bad) }
        }
        XCTAssertNil(GroupNaming.problem(with: "Ab"))
        XCTAssertNil(GroupNaming.problem(with: "O'Brien & Sons"))
        XCTAssertEqual(e.setGroupName("  North   Star "), .applied)
        XCTAssertEqual(e.groupName, "North Star")
        XCTAssertEqual(try reload(e).groupName, "North Star")
        XCTAssertEqual(e.setGroupName(""), .applied)
        XCTAssertEqual(e.groupName, "Harper Group")
    }

    func testPriceBarsAreTheClosesThatHappened() throws {
        var (e, _) = try cafeEngine()
        let id = PriceBook.cryptoKey("BTC")
        var closes: [Int: Double] = [:]
        for _ in 0..<45 {
            e.nextDay()
            closes[e.state.week * 7 + e.state.day] = PriceBook.rounded(e.state.rest[StateKey.crypto]?["BTC"]["p"].double ?? 0)
        }
        let s = e.priceSeries(id)
        XCTAssertEqual(s.daily.count, PriceBook.dailyKept - 1)
        for (i, bar) in s.daily.enumerated() {
            XCTAssertEqual(bar.close, closes[bar.stamp])
            XCTAssertEqual(bar.open, closes[bar.stamp - 1])
            XCTAssertEqual(bar.high, max(bar.open, bar.close))
            XCTAssertEqual(bar.low, min(bar.open, bar.close))
            if i > 0 { XCTAssertEqual(bar.stamp, s.daily[i - 1].stamp + 1) }
        }
        XCTAssertEqual(s.weekly.last?.close, s.daily.last?.close)
        for (i, bar) in s.weekly.enumerated() where i > 0 {
            XCTAssertEqual(bar.open, s.weekly[i - 1].close)
            let days = closes.filter { $0.key / 7 == bar.stamp }.values
            XCTAssertEqual(bar.high, max(bar.open, days.max() ?? bar.open))
            XCTAssertEqual(bar.low, min(bar.open, days.min() ?? bar.open))
        }
        XCTAssertNotNil(s.since)
        XCTAssertEqual(try reload(e).priceSeries(id), s)
    }

    func testAHoldingsAssetFindsItsPriceHistory() {
        XCTAssertEqual(PriceBook.key(assetID: "fund:WORLD"), PriceBook.fundKey("WORLD"))
        XCTAssertEqual(PriceBook.key(assetID: "crypto:BTC"), PriceBook.cryptoKey("BTC"))
        XCTAssertNil(PriceBook.key(assetID: "managed:fm"))
    }

    func testPriceHistoryIsCapped() {
        var entry = PriceBook.Entry()
        for stamp in 0..<1000 { entry.record(Double(100 + stamp % 9), stamp: stamp) }
        XCTAssertEqual(entry.closes.count, PriceBook.dailyKept)
        XCTAssertEqual(entry.series.weekly.count, PriceBook.weeklyKept)
        XCTAssertEqual(PriceBook.Entry(entry.json).series, entry.series)
    }

    func testAnOldSaveOpensUnchangedAndStartsItsHistoryWithWhatItHas() throws {
        var e = try oldSave()
        XCTAssertNil(e.state.rest[PriceBook.key])
        XCTAssertEqual(e.priceSeries(PriceBook.cryptoKey("BTC")), PriceSeries())
        XCTAssertFalse(e.hasOwnGroupName)
        XCTAssertEqual(try reload(e).state, e.state)
        for co in e.state.companies { XCTAssertNil(e.customerHours(companyID: co.id)?.turnedAway, "an old day never says who was turned away") }
        let week = e.state.week
        e.nextDay()
        let s = e.priceSeries(PriceBook.cryptoKey("BTC"))
        XCTAssertTrue(s.daily.isEmpty, "one close makes no daily bar and none is made up")
        XCTAssertLessThanOrEqual(s.weekly.count, week + 2)
        XCTAssertNotNil(s.since)
        XCTAssertEqual(try reload(e).priceSeries(PriceBook.cryptoKey("BTC")), s)
    }

    func testNetWorthChangeUsesATrueEarlierValue() throws {
        var (e, _) = try cafeEngine()
        e.resetHistory()
        XCTAssertNil(e.netWorthChange(days: 30))
        for _ in 0..<5 { e.nextDay() }
        let early = try XCTUnwrap(e.netWorthChange(days: 30))
        XCTAssertEqual(early.days, 5)
        XCTAssertEqual(early.amount, jsRound(e.netWorth.total) - e.dayHistory.netWorth[0])
        for _ in 0..<35 { e.nextDay() }
        let month = try XCTUnwrap(e.netWorthChange(days: 30))
        let series = e.dayHistory.netWorth
        XCTAssertEqual(month.days, 30)
        XCTAssertEqual(month.amount, jsRound(e.netWorth.total) - series[series.count - 31])
        XCTAssertEqual(e.companiesChange(days: 30)?.days, 30)
    }
}
