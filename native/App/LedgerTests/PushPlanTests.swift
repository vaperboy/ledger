import XCTest
@testable import Ledger

@MainActor
final class PushPlanTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Oslo") ?? .gmt
        return c
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    private func input(now: Date, sentToday: Int = 0, enabled: Set<PushCategory> = Set(PushCategory.allCases),
                       serious: PushPlanner.Waiting? = nil, waiting: [PushPlanner.Waiting] = []) -> PushPlanner.Input {
        PushPlanner.Input(now: now, calendar: calendar, reminderHour: 18, enabled: enabled, sentToday: sentToday,
                          companyName: "Cafe", serious: serious, waiting: waiting)
    }

    func testQuietHoursMoveAlertsToEight() {
        XCTAssertEqual(PushPlanner.outsideQuietHours(date(10, 21, 59), calendar: calendar), date(10, 21, 59))
        XCTAssertEqual(PushPlanner.outsideQuietHours(date(10, 22), calendar: calendar), date(11, 8))
        XCTAssertEqual(PushPlanner.outsideQuietHours(date(11, 0), calendar: calendar), date(11, 8))
        XCTAssertEqual(PushPlanner.outsideQuietHours(date(11, 7, 59), calendar: calendar), date(11, 8))
        XCTAssertEqual(PushPlanner.outsideQuietHours(date(11, 8), calendar: calendar), date(11, 8))
    }

    func testDailyReminderStartsTomorrow() {
        let alerts = PushPlanner.plan(input(now: date(10, 9)))
        XCTAssertEqual(alerts.map(\.date), [date(11, 18), date(12, 18), date(13, 18)])
        XCTAssertEqual(Set(alerts.map(\.category)), [.daily])
    }

    func testSwitchesOffPlanNothing() {
        let w = PushPlanner.Waiting(id: "ledger.jv.urgent", title: "Cafe")
        XCTAssertTrue(PushPlanner.plan(input(now: date(10, 9), enabled: [], serious: w, waiting: [w])).isEmpty)
    }

    func testSeriousIsFirstWhenTheDayIsNearlyFull() {
        let serious = PushPlanner.Waiting(id: "ledger.serious", title: "Cafe", message: 7)
        let planned = PushPlanner.Waiting(id: "ledger.jv.planned", title: "Cafe")
        let alerts = PushPlanner.plan(input(now: date(10, 9), sentToday: 2, serious: serious, waiting: [planned]))
        let today = alerts.filter { calendar.isDate($0.date, inSameDayAs: date(10, 9)) }
        XCTAssertEqual(today.map(\.id), ["ledger.serious"])
        XCTAssertEqual(today.first?.message, 7)
    }

    func testOnlySeriousPassesWhenTheCapIsSpent() {
        let serious = PushPlanner.Waiting(id: "ledger.serious", title: "Cafe", message: 7)
        let planned = PushPlanner.Waiting(id: "ledger.jv.planned", title: "Cafe")
        let now = date(10, 1)
        let alerts = PushPlanner.plan(input(now: now, sentToday: 3, serious: serious, waiting: [planned]))
        XCTAssertEqual(alerts.filter { calendar.isDate($0.date, inSameDayAs: now) }.map(\.id), ["ledger.serious"])
    }

    func testNeverMoreThanThreeADay() {
        let serious = PushPlanner.Waiting(id: "ledger.serious", title: "Cafe")
        let waiting = ["ledger.jv.urgent", "ledger.jv.planned", "ledger.expiry"].map { PushPlanner.Waiting(id: $0, title: "Cafe") }
        let alerts = PushPlanner.plan(input(now: date(10, 21), serious: serious, waiting: waiting))
        let days = Dictionary(grouping: alerts) { calendar.startOfDay(for: $0.date) }
        XCTAssertTrue(days.values.allSatisfy { $0.count <= PushPlanner.dailyCap })
        XCTAssertTrue(alerts.allSatisfy { (8..<22).contains(calendar.component(.hour, from: $0.date)) })
    }

    func testEveryCategoryHasARoute() {
        for c in PushCategory.allCases where c != .daily {
            XCTAssertNotEqual(PushRoute.from(category: c.rawValue, message: nil), .home, c.rawValue)
        }
        XCTAssertEqual(PushRoute.from(category: "events", message: 4), .message(4))
        XCTAssertEqual(PushRoute.from(category: "summary", message: nil), .inbox)
        XCTAssertEqual(PushRoute.from(category: "daily", message: nil), .home)
        XCTAssertEqual(PushRoute.from(category: "messages", message: nil), .friends)
        XCTAssertEqual(PushRoute.from(category: "rank", message: nil), .rankings)
        XCTAssertEqual(PushRoute.from(category: nil, message: nil), .home)
    }

    func testPlanPayloadCarriesCategoryAndTimeOnly() throws {
        let alert = LocalAlert(id: "ledger.serious", category: .events, title: "Cafe", body: "b", date: date(10, 12), message: 3)
        let params = PushPlanPayload(timezone: "Europe/Oslo", reminderHour: 18, alerts: [alert]).rpcParams
        let local = try XCTUnwrap(params["p_local"] as? [[String: Any]])
        XCTAssertEqual(local.first?["category"] as? String, "events")
        XCTAssertEqual(local.first?["at"] as? Double, date(10, 12).timeIntervalSince1970)
        XCTAssertEqual(Set(local.first.map { Array($0.keys) } ?? []), ["category", "at"])
    }
}
