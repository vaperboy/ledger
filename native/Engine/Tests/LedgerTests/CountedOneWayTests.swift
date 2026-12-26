import XCTest
import GameCore
import Countries
import Finance
@testable import Simulation
@testable import Businesses

final class CountedOneWayTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7, story: .fresh, tradeID: "cafe", companyName: "C")
        let id = try XCTUnwrap(e.state.companies.first?.id)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        return (e, id)
    }

    private func setLastWeek(_ e: inout GameEngine, _ id: Int, units: Double, demand: Double, capacity: Double) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let util: Double = capacity > 0 ? units / capacity : 0
            s.companies[i].set("lastW", .object(["units": .number(units), "rev": 0, "cogs": 0, "D": .number(demand), "cap": .number(capacity), "util": .number(util)]))
        }
    }

    private func setToday(_ e: inout GameEngine, _ id: Int, served: Double, away: Double, soldOut: Double) throws {
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var day = s.day
            while !DailyTrade.trades(bd, week: GameCalendar.cycle(companyID: id, week: s.week, day: day), day: day) && day < 6 { day += 1 }
            s.day = day
            let cycle = GameCalendar.cycle(companyID: id, week: s.week, day: day)
            var row: [String: JSONValue] = ["u": .number(served), "r": .number(served * 4), "x": .number(away)]
            if soldOut > 0 { row["so"] = .number(soldOut) }
            s.companies[i].set(CompanyKey.dayLog, .object(["w": .number(Double(cycle)), "days": .object([String(day): .object(row)])]))
        }
    }

    func testProductRowsKeepTheLastSevenDaysOnEverySlot() throws {
        let (e, id) = try cafe()
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        for slot in 0..<7 {
            var s = e.state
            s.companies[0].id = slot
            s.companies[0].set("itemDays", .array([]))
            for n in 0..<14 {
                let week = 5 + n / 7, day = n % 7
                SalesItems.recordDay(&s, companyIndex: 0, bd, units: 10, week: GameCalendar.cycle(companyID: slot, week: week, day: day), day: day, World(state: s, data: e.data))
                let co = s.companies[0]
                let units = SalesItems.items(co, bd).reduce(0) { $0 + SalesItems.recentSale(co, itemID: $1.id).units }
                XCTAssertEqual(units, 10 * min(n + 1, 7), "slot \(slot) day \(n)")
                XCTAssertEqual(SalesItems.soldOn(co, bd, week: week, day: day).reduce(0) { $0 + $1.units }, 10, "slot \(slot) day \(n)")
            }
        }
        XCTAssertNotNil(e.state.company(id))
    }

    func testASoldOutWeekIsNotCalledRoomForMore() throws {
        var (e, id) = try cafe()
        setLastWeek(&e, id, units: 40, demand: 45, capacity: 100)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set(CompanyKey.lastDayLog, .object(["w": .number(-1), "days": .object([:]), "so": .number(2), "lost": .number(9)]))
        }
        let limit = try XCTUnwrap(e.operationsFigures(companyID: id)).limit
        XCTAssertEqual(limit.kind, .held)
        XCTAssertTrue(limit.text.hasPrefix("Sold out on 2 days"), limit.text)
    }

    func testPeopleWhoLeftTodayAreNotCalledRoomForMore() throws {
        var (e, id) = try cafe()
        setLastWeek(&e, id, units: 40, demand: 45, capacity: 100)
        try setToday(&e, id, served: 13, away: 4, soldOut: 0)
        let limit = try XCTUnwrap(e.operationsFigures(companyID: id)).limit
        XCTAssertNotEqual(limit.text, "Room for more customers.")
        XCTAssertTrue(limit.text.contains("turned away"), limit.text)
    }

    func testTodaysEmptyShelfIsTheReason() throws {
        var (e, id) = try cafe()
        setLastWeek(&e, id, units: 40, demand: 45, capacity: 100)
        try setToday(&e, id, served: 13, away: 0, soldOut: 4)
        let limit = try XCTUnwrap(e.operationsFigures(companyID: id)).limit
        XCTAssertEqual(limit.kind, .held)
        XCTAssertEqual(limit.text, "Sold out: 4 customers went home without buying")
    }

    func testAnEmptyShelfIsNotCountedAsTurnedAway() throws {
        let (e, id) = try cafe()
        var co = try XCTUnwrap(e.state.company(id))
        var staff = e.state.staff(of: co)
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        var log = DailyTrade.Log(week: 0)
        var random = e.state.random
        let day = try XCTUnwrap((0..<7).first { DailyTrade.trades(bd, week: 0, day: $0) && !Shelf.isDeliveryDay(bd, weekday: DailyTrade.weekday(week: 0, day: $0)) }
            ?? (0..<7).first { DailyTrade.trades(bd, week: 0, day: $0) })
        co.set(CompanyKey.shelf, 13)
        let result = DailyTrade.tradeDay(&co, &staff, bd, &log, week: 0, day: day, demand: 2000, capacity: 70000, price: 4, vat: 0, stockFactor: 1,
                                         salesRoles: e.data.catalog.tables.salesRoles, people: e.state.people, random: &random)
        let row = try XCTUnwrap(log.days[String(day)])
        XCTAssertGreaterThan(result.wanted, result.shelf)
        XCTAssertLessThanOrEqual(result.wanted, result.room)
        XCTAssertEqual(row["x"].double - row["so"].double, 0)
        XCTAssertEqual(row["so"].double, result.wanted - result.shelf)
    }

    func testHoursSaySoldOutApartFromTurnedAway() throws {
        var (e, id) = try cafe()
        try setToday(&e, id, served: 13, away: 0, soldOut: 4)
        let h = try XCTUnwrap(e.customerHours(companyID: id))
        XCTAssertEqual(h.turnedAway, 0)
        XCTAssertEqual(h.soldOut, 4)
    }

    func testAnItemRowUsesOnePace() throws {
        var (e, id) = try cafe()
        e.playDaysAttended(20)
        let items = e.stockOutlook(companyID: id, supplies: false)
        let showcase = try GameEngine.showcase(days: 40, extraTrades: ["kiosk", "bakery", "boutique", "florist"])
        let rows = items.map { (e.state.company(id), $0) } + showcase.state.liveCompanies.flatMap { co in showcase.stockOutlook(companyID: co.id, supplies: false).map { (Optional(co), $0) } }
        XCTAssertFalse(rows.isEmpty)
        for (co, row) in rows {
            guard let days = row.daysLeft else {
                let record = try XCTUnwrap(ItemModels.record(try XCTUnwrap(co), itemID: row.id), row.name)
                if !ItemModels.isMadeFresh(record) { XCTAssertEqual(row.perDay, 0, accuracy: 0.001, row.name) }
                continue
            }
            XCTAssertEqual(Double(row.onHand) / row.perDay, days, accuracy: 1e-6, row.name)
        }
    }

    func testNoHourWithCustomersIsLeftWithoutStaff() throws {
        var (e, id) = try cafe()
        e.playDaysAttended(7)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let keep = s.staff(of: s.companies[i]).prefix(1)
            s[staffAt: i] = Array(keep)
        }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertTrue(co.managerID != nil || co.ownerHours > 0)
        let h = try XCTUnwrap(e.customerHours(companyID: id))
        for hour in 0..<24 where h.lastDay[hour] > 0 { XCTAssertGreaterThan(h.staffByHour[hour], 0, "\(hour):00") }
    }

    func testALossOverThirtyDaysIsNotCalledHealthy() throws {
        var e = try GameEngine.showcase(days: 120)
        let id = try XCTUnwrap(e.state.liveCompanies.first { $0.type == "cafe" }).id
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            Payments.injectCash(&s, companyID: id, amount: 2_000_000)
            Payments.companyPays(&s, companyID: s.companies[i].id, amount: 1_000_000, category: "oth", label: "One large repair")
        }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertLessThan(try XCTUnwrap(e.businessResults(companyID: id)).lastThirtyDays.estimatedProfit, 0)
        let h = e.companyHealth(co)
        XCTAssertNotEqual(h.health, .healthy, h.healthReason)
        XCTAssertNotEqual(h.health, .thriving, h.healthReason)
    }

    func testVenueGaugesUsePlainWords() throws {
        let venues = ["foodtruck", "cafe", "restaurant", "nightclub", "gym", "hotel", "casino", "fun", "skires", "indoorski", "pcbang", "nursery", "carehome", "pub", "icecream", "cinema", "theatre"]
        let e = try GameEngine.showcase(days: 30, extraTrades: venues.filter { $0 != "cafe" && $0 != "gym" })
        var labels: [String: String] = [:]
        for co in e.state.liveCompanies {
            let g = try XCTUnwrap(e.tradeGauge(companyID: co.id), co.type)
            labels[co.type] = g.label
            XCTAssertFalse(g.label.contains("Covers"), co.type)
            guard g.hasData else { continue }
            XCTAssertTrue(g.caption.hasPrefix("room for "), "\(co.type): \(g.caption)")
            XCTAssertFalse(g.caption.contains("last week"), co.type)
        }
        for (trade, word) in ["cafe": "Customers served", "cinema": "Tickets sold", "theatre": "Tickets sold", "nursery": "Children", "carehome": "Residents", "gym": "Members"] {
            if let label = labels[trade] { XCTAssertEqual(label, word, trade) }
        }
        XCTAssertNotNil(labels["cafe"])
        XCTAssertNotNil(labels["gym"])
    }
}
