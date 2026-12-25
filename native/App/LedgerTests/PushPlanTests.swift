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

    func testEachReminderNamesSomethingFromTheGameAndTheStreakComesOnDaySix() {
        var wanted = input(now: date(10, 9))
        wanted.facts = ["You made 4 sales on your last day.", "20 XP left to level 2."]
        wanted.streakDays = 5
        let alerts = PushPlanner.plan(wanted)
        XCTAssertEqual(alerts.map(\.body), ["You made 4 sales on your last day.", "20 XP left to level 2.", "You made 4 sales on your last day.",
                                            "Your 5-day streak is still safe if you open today or tomorrow."])
        XCTAssertEqual(alerts.last?.date, date(16, 18))
        XCTAssertEqual(alerts.last?.id, "ledger.streak")
        XCTAssertTrue(PushPlanner.identifiers.contains("ledger.streak"))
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

    private func news(_ key: String, _ category: PushCategory = .money, urgent: Bool = false) -> PushPlanner.News {
        PushPlanner.News(category: category, page: "tax", keys: [key], title: "Tax bill due", body: "Your tax is due. Pay it in Bank.", urgent: urgent)
    }

    func testNewsIsPlannedOnceAndCarriesItsPage() {
        var wanted = input(now: date(10, 9))
        wanted.news = [news("a"), news("b", .property, urgent: true)]
        let first = PushPlanner.plan(wanted).filter { $0.id.hasPrefix("ledger.news.") }
        XCTAssertEqual(first.map(\.date), [date(10, 13), date(10, 11)].sorted())
        XCTAssertEqual(Set(first.compactMap(\.page)), ["tax"])
        wanted.delivered = ["a", "b"]
        XCTAssertTrue(PushPlanner.plan(wanted).allSatisfy { !$0.id.hasPrefix("ledger.news.") })
    }

    func testNewsWaitsForADayWithRoomAndRespectsSwitches() {
        var full = input(now: date(10, 9), sentToday: 3)
        full.news = [news("a", urgent: true)]
        let moved = PushPlanner.plan(full).first { $0.id == "ledger.news.1" }
        XCTAssertEqual(moved?.date, date(11, 18))
        var off = input(now: date(10, 9), enabled: [.daily])
        off.news = [news("a")]
        XCTAssertTrue(PushPlanner.plan(off).allSatisfy { $0.category == .daily })
        var many = input(now: date(10, 9))
        many.news = (0..<20).map { news("k\($0)") }
        let alerts = PushPlanner.plan(many)
        let days = Dictionary(grouping: alerts) { calendar.startOfDay(for: $0.date) }
        XCTAssertTrue(days.values.allSatisfy { $0.count <= PushPlanner.dailyCap })
        XCTAssertLessThanOrEqual(alerts.count, 16)
    }

    func testAPageInThePushOpensThatPage() {
        XCTAssertEqual(PushRoute.from(category: "sale", message: nil, page: "mylistings"), .myListings)
        XCTAssertEqual(PushRoute.from(category: "bid", message: nil, page: "offers"), .offers)
        XCTAssertEqual(PushRoute.from(category: "money", message: nil, page: "trouble"), .trouble)
        XCTAssertEqual(PushRoute.from(category: "rewards", message: nil, page: "pass"), .pass)
        XCTAssertEqual(PushRoute.from(category: "city", message: nil, page: "map"), .map)
        XCTAssertEqual(PushRoute.from(category: "property", message: nil, page: "nowhere"), .homes)
        XCTAssertEqual(PushRoute.from(category: "summary", message: nil, page: "map"), .inbox)
        XCTAssertEqual(PushRoute.from(category: "rewards", message: nil, page: "group"), .groupGoals)
        XCTAssertEqual(PushRoute.from(category: "events", message: nil, page: "inbox"), .inbox)
    }

    func testDeliveredNewsIsRememberedAndCancelledNewsIsNot() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "push.news.tests"))
        defaults.removePersistentDomain(forName: "push.news.tests")
        let due = LocalAlert(id: "ledger.news.1", category: .money, title: "t", body: "b", date: date(10, 12), keys: ["a"])
        let later = LocalAlert(id: "ledger.news.2", category: .money, title: "t", body: "b", date: date(12, 12), keys: ["b"])
        PushAlerts.newsScheduled([due, later], defaults: defaults)
        PushAlerts.newsCancelled(now: date(11, 9), defaults: defaults)
        XCTAssertEqual(PushAlerts.newsDelivered(now: date(13, 9), defaults: defaults), ["a"])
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
