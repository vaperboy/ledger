import XCTest
import GameCore
@testable import Businesses
import Simulation
import Countries
import Finance

final class TeamFactsTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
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

    private func hireBarista(_ e: inout GameEngine, _ id: Int) {
        e.update { s, data, _ in
            var person = Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", state: &s, data: data)
            person.employerID = id
            s.people[person.id] = person
            var member = StaffMember(raw: [:])
            member.id = person.id
            member.set("role", person.role)
            member.monthlyWage = person.askingMonthlyWage
            member.hiredWeek = s.week
            member.payBasis = "hour"
            member.lastRaiseWeek = s.week
            s.hireStaff(member, intoBusiness: id)
        }
    }

    private func playToATradingDay(_ e: inout GameEngine, _ id: Int) throws {
        for _ in 0..<14 {
            e.playDaysAttended(1)
            if e.customerHours(companyID: id)?.daysAgo == 0 { return }
        }
        XCTFail("no trading day, status \(String(describing: e.state.company(id)?.status))")
    }

    private func hireManager(_ e: inout GameEngine, _ id: Int) throws {
        let p = try XCTUnwrap(e.searchManagers(companyID: id)?.first)
        XCTAssertEqual(e.hireManager(personID: p.id, companyID: id, monthlyWage: p.askingMonthlyWage * 1.3), .ok)
    }

    func testPeopleWhoFoundItSoldOutAreNotCountedAsTurnedAway() throws {
        var (e, id) = try cafe()
        try playToATradingDay(&e, id)
        let week = e.state.week, day = e.state.day
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let cycle = GameCalendar.cycle(companyID: id, week: week, day: day)
            var log = s.companies[i].value(CompanyKey.dayLog)
            XCTAssertEqual(log["w"].int, cycle)
            log["days"][String(day)]["x"] = .number(4)
            log["days"][String(day)]["so"] = .number(4)
            s.companies[i].set(CompanyKey.dayLog, log)
        }
        let h = try XCTUnwrap(e.customerHours(companyID: id))
        XCTAssertEqual(h.turnedAway, 0)
        XCTAssertEqual(h.soldOut, 4)
    }

    func testAnEmptyShelfIsWrittenDownAsSoldOut() throws {
        let (e, id) = try cafe()
        var co = try XCTUnwrap(e.state.company(id))
        var staff = e.state.staff(of: co)
        let bd = try XCTUnwrap(e.data.catalog["boutique"])
        var log = DailyTrade.Log(week: 0)
        var random = e.state.random
        let day = try XCTUnwrap((0..<7).first { DailyTrade.trades(bd, week: 0, day: $0) && !Shelf.isDeliveryDay(bd, weekday: DailyTrade.weekday(week: 0, day: $0)) })
        co.set(CompanyKey.shelf, 1)
        _ = DailyTrade.tradeDay(&co, &staff, bd, &log, week: 0, day: day, demand: 2000, capacity: 100_000, price: 4, vat: 0, stockFactor: 1,
                                salesRoles: e.data.catalog.tables.salesRoles, people: e.state.people, random: &random)
        let row = try XCTUnwrap(log.days[String(day)])
        XCTAssertGreaterThan(row["so"].int, 0)
        XCTAssertEqual(row["x"].int, row["so"].int)
    }

    func testNoHourWithCustomersIsShownWithNobodyThere() throws {
        var (e, id) = try cafe()
        hireBarista(&e, id)
        try playToATradingDay(&e, id)
        try hireManager(&e, id)
        let h = try XCTUnwrap(e.customerHours(companyID: id))
        XCTAssertGreaterThan(h.staffTotal, 0)
        for hour in h.openFrom..<h.openTo { XCTAssertGreaterThan(h.staffByHour[hour], 0, "\(hour):00") }
    }

    func testGiveUpsADayAreTheAverageOfTheDaysWritten() throws {
        var (e, id) = try cafe()
        hireBarista(&e, id)
        try playToATradingDay(&e, id)
        let week = e.state.week, day = e.state.day
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let cycle = GameCalendar.cycle(companyID: id, week: week, day: day)
            var log = s.companies[i].value(CompanyKey.dayLog)
            XCTAssertEqual(log["w"].int, cycle)
            log["days"][String(day)]["x"] = .number(40)
            s.companies[i].set(CompanyKey.dayLog, log)
        }
        let h = try XCTUnwrap(e.customerHours(companyID: id))
        let aDay = try XCTUnwrap(h.turnedAwayADay)
        XCTAssertGreaterThanOrEqual(aDay, 40 / h.daysAveraged)
        XCTAssertLessThanOrEqual(aDay, 40)
    }

    func testTheShiftRowsAddUpToTheStaffByHour() throws {
        var (e, id) = try cafe()
        hireBarista(&e, id)
        try playToATradingDay(&e, id)
        let rows = e.crewShifts(companyID: id)
        XCTAssertEqual(rows.map(\.id), e.state.staff(ofBusiness: id).map(\.id))
        let h = try XCTUnwrap(e.customerHours(companyID: id))
        for hour in h.openFrom..<h.openTo {
            XCTAssertLessThanOrEqual(rows.filter { $0.from <= hour && hour < $0.to }.count, h.staffByHour[hour], "\(hour):00")
        }
        XCTAssertGreaterThan(try XCTUnwrap(e.customersADay(companyID: id)), 0)
    }

    func testAHireIsPreviewedFromRealCapacityAndSumsUpAfterwards() throws {
        var (e, id) = try cafe()
        hireBarista(&e, id)
        try playToATradingDay(&e, id)
        let now = try XCTUnwrap(e.customersADay(companyID: id))
        let with = try XCTUnwrap(e.customersADay(companyID: id, adding: "barista"))
        XCTAssertGreaterThanOrEqual(with, now)
        let h = try XCTUnwrap(e.customerHours(companyID: id))
        XCTAssertEqual(h.spread(h.served), h.lastDay)
        let before = e.state
        let same = e.hireEffect(companyID: id, before: before)
        XCTAssertEqual(same.gaveUp, h.turnedAway)
        XCTAssertEqual(same.stillGiveUp, h.turnedAway)
        XCTAssertEqual(same.profitADay, 0)
        hireBarista(&e, id)
        let after = e.hireEffect(companyID: id, before: before)
        XCTAssertLessThanOrEqual(try XCTUnwrap(after.stillGiveUp), try XCTUnwrap(after.gaveUp))
        XCTAssertNotNil(after.profitADay)
    }

    func testSuggestedRolesAreNotEmptyPlaces() throws {
        var (e, id) = try cafe()
        for row in e.staffingPlan(companyID: id) where row.role != StaffingPlan.managerRole {
            XCTAssertTrue(e.setHeadcountTarget(companyID: id, role: row.role, target: row.filled))
        }
        for opening in e.teamOpenings(companyID: id) { XCTAssertTrue(opening.suggested, opening.role) }
        XCTAssertTrue(e.setHeadcountTarget(companyID: id, role: "barista", target: 9))
        XCTAssertEqual(e.teamOpenings(companyID: id).map(\.suggested), [false])
    }

    func testAManagedShopWithNoWorkersDoesNotSayNoStaff() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].ownerHours = 0 }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertTrue(e.state.staff(of: co).isEmpty)
        XCTAssertEqual(e.noStaffWords(companyID: id), "No staff yet")
        try hireManager(&e, id)
        XCTAssertEqual(e.noStaffWords(companyID: id), "No workers yet")
    }

    func testWeeksAreNumberedFromOne() {
        XCTAssertEqual(GameCalendar.weekNumber(0), 1)
        XCTAssertEqual(GameCalendar.weekNumber(11), 12)
    }
}
