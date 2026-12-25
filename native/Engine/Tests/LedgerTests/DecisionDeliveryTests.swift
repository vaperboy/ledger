import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class DecisionDeliveryTests: XCTestCase {
    private func cafe(seed: Int = 21) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine(seed: seed, ladder: true)
        let id = ScenarioTests.start(&e, "cafe")
        UnlocksTests.opened(&e, id, weeksAgo: 10)
        return (e, id)
    }

    private func route(_ from: String, _ title: String, tone: String = "n", sev: Int = 0, open: Bool = false, owner: Bool = true, kind: String = "info") -> MessageRoute {
        MessageRoutes.classify(kind: kind, from: from, title: title, status: open ? "open" : "done", hasOptions: open, tone: tone, sev: sev, ownerAddressed: owner)
    }

    func testEachKindOfMessageHasOneRoute() {
        XCTAssertEqual(route("Cafe", "A guest asks", open: true), .decision)
        XCTAssertEqual(route("Cafe", "A guest asks", open: true, owner: false), .inbox, "a desk's question stays with the desk")
        XCTAssertEqual(route("Bank", "Missed loan payment at Cafe", tone: "bad", sev: 3), .alert)
        XCTAssertEqual(route("Competition authority", "Price collusion uncovered at Cafe", tone: "bad"), .alert)
        XCTAssertEqual(route("Your broker", "A market crash looks close", tone: "bad"), .alert)
        XCTAssertEqual(route("X", "t", tone: "bad", sev: 3, owner: false), .inbox, "something a desk handled is not an alert")
        XCTAssertEqual(route("Payroll", "Payday: 900 paid"), .drop)
        XCTAssertEqual(route("Trophy wall", "First million", tone: "good"), .drop)
        XCTAssertEqual(route("Ambition", "Milestone: Ten shops", tone: "good"), .drop)
        XCTAssertEqual(route("Ambition", "What do you want to build?"), .inbox)
        XCTAssertEqual(route("Ann", "Cafe: what I did"), .report)
        XCTAssertEqual(route("Deliveries", "Parcel arrived"), .report)
        XCTAssertEqual(route("Market", "Rival opens next to Cafe"), .report)
        XCTAssertEqual(route("Market research", "Survey ready for Cafe", kind: "doc"), .inbox)
        XCTAssertEqual(route("Cafe", "A quiet week"), .inbox)
    }

    func testAReportLineIsOneNewsMessageAndIsNotRepeated() throws {
        var (e, id) = try cafe()
        let before: Int = e.state.messages.count
        e.update { s, _, _ in
            s.addMessage(from: "Deliveries", title: "Parcel arrived", body: "b", companyID: id)
            s.note("Parcel arrived", companyID: id)
        }
        XCTAssertEqual(e.state.messages.count, before + 1)
        XCTAssertEqual(e.state.inboxMessages.filter { $0.title == "Parcel arrived" }.count, 0)
        XCTAssertEqual(e.state.feedToday().map { $0.title }.filter { $0 == "Parcel arrived" }, ["Parcel arrived"])
        XCTAssertEqual(e.state.reportLines.filter { $0.title == "Parcel arrived" }.count, 1)
    }

    func testOneDecisionPopsUpAtATimeAndLaterMovesItToTheInbox() throws {
        var (e, id) = try cafe()
        var first = 0, second = 0
        e.update { s, _, _ in
            first = s.addMessage(kind: "ask", from: "Cafe", title: "One", body: "b", companyID: id, status: "open", options: [.option("Yes")])
            second = s.addMessage(kind: "ask", from: "Cafe", title: "Two", body: "b", companyID: id, status: "open", options: [.option("Yes")])
        }
        XCTAssertEqual(Array(e.popupDecisions.map { $0.id }.prefix(2)), [first, second], "oldest first")
        XCTAssertTrue(e.suggestions(limit: 20).contains { $0.action == .openMessage(first) })
        e.deferDecision(messageID: first)
        XCTAssertFalse(e.popupDecisions.contains { $0.id == first })
        let m = try XCTUnwrap(e.state.messages.first { $0.id == first })
        XCTAssertEqual(e.decisionChannel(m), .inbox)
        XCTAssertFalse(e.suggestions(limit: 20).contains { $0.action == .openMessage(first) }, "Home no longer shows it")
        XCTAssertEqual(m.status, "open", "it can still be answered from the inbox")
        XCTAssertEqual(e.popupDecisions.first?.id, second)
    }

    func testNeedsYouCountsEveryOpenDecisionIncludingTheWeeklyPlan() throws {
        var (e, id) = try cafe()
        var first = 0, second = 0, plan = 0
        e.update { s, _, _ in
            first = s.addMessage(kind: "ask", from: "Cafe", title: "One", body: "b", companyID: id, status: "open", options: [.option("Yes")])
            second = s.addMessage(kind: "ask", from: "Cafe", title: "Two", body: "b", companyID: id, status: "open", options: [.option("Yes")])
            plan = s.addMessage(kind: "ask", from: "Weekly plan", title: "Plan", body: "b", companyID: id, status: "open", options: [.option("Push sales")], action: WeeklyFocus.action)
        }
        e.deferDecision(messageID: first)
        XCTAssertEqual(e.needsYou.map { $0.id }.filter { [first, second, plan].contains($0) }, [first, second, plan])
        XCTAssertTrue(e.popupDecisions.contains { $0.id == second })
        XCTAssertFalse(e.popupDecisions.contains { $0.id == first })
    }

    func testTheWeeklyPlanGoesToTheInboxAndIsAnsweredThere() throws {
        var (e, id) = try cafe()
        var plan = 0
        e.update { s, _, _ in plan = s.addMessage(kind: "ask", from: "Weekly plan", title: "Plan", body: "b", companyID: id, status: "open", options: [.option("Push sales")], action: WeeklyFocus.action) }
        for level in [FeatureUnlocks.unlockLevel(.weeklyPlan), FeatureUnlocks.unlockLevel(.bigTrades)] {
            UnlocksTests.level(&e, level)
            XCTAssertFalse(e.popupDecisions.contains { $0.id == plan })
            XCTAssertEqual(e.decisionChannel(try XCTUnwrap(e.state.messages.first { $0.id == plan })), .inbox)
            XCTAssertTrue(e.needsYou.contains { $0.id == plan })
            XCTAssertTrue(e.state.inboxMessages.contains { $0.id == plan })
        }
        XCTAssertTrue(e.answer(messageID: plan, option: 0))
        XCTAssertFalse(e.needsYou.contains { $0.id == plan })
    }

    func testAnAlertPopsUpOnceAndStaysAsAMessage() throws {
        var (e, _) = try cafe()
        var id = 0
        e.update { s, _, _ in id = s.addMessage(from: "Bank", title: "Final warning: forced sale in 3 weeks", body: "b", tone: "bad") }
        XCTAssertEqual(e.popupAlerts.map { $0.id }, [id])
        e.markAlertShown(messageID: id)
        XCTAssertTrue(e.popupAlerts.isEmpty)
        XCTAssertTrue(e.state.messages.contains { $0.id == id })
    }
}

final class InboxBadgeTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine(seed: 21, ladder: true)
        let id = ScenarioTests.start(&e, "cafe")
        UnlocksTests.opened(&e, id, weeksAgo: 10)
        return (e, id)
    }

    func testBadgeReachesZeroAfterReadingAndAnswering() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in s.messages.removeAll() }
        XCTAssertEqual(e.inboxBadgeCount, 0)
        var ask = 0
        e.update { s, _, _ in
            s.addMessage(from: "Cafe", title: "A quiet week", body: "b", companyID: id)
            ask = s.addMessage(kind: "ask", from: "Cafe", title: "Guest asks", body: "b", companyID: id, status: "open", options: [.option("Yes")])
            s.addMessage(kind: "ask", from: "Weekly plan", title: "Weekly plan", body: "b", companyID: id, status: "open", options: [.option("Leave it")], action: WeeklyFocus.action, sev: 1)
        }
        XCTAssertEqual(e.inboxBadgeCount, 2)
        e.update { s, _, _ in for i in s.messages.indices where !DecisionPopups.countsForBadge(s.messages[i]) { s.messages[i].isRead = true } }
        XCTAssertEqual(e.inboxBadgeCount, 1)
        _ = e.answer(messageID: ask, option: 0)
        XCTAssertEqual(e.inboxBadgeCount, 0)
    }

    func testTheWeeklyPlanNeverKeepsTheBadgeOn() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            s.messages.removeAll()
            s.addMessage(kind: "ask", from: "Weekly plan", title: "Weekly plan", body: "b", companyID: id, status: "open", options: [.option("Leave it")], action: WeeklyFocus.action, sev: 1)
        }
        XCTAssertEqual(e.inboxBadgeCount, 0)
    }

    func testAnOpenMessageWithNoOptionsDoesNotCount() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            s.messages.removeAll()
            s.addMessage(kind: "ask", from: "Cafe", title: "t", body: "b", companyID: id, status: "open", options: [])
        }
        XCTAssertEqual(e.inboxBadgeCount, 0)
    }
}

final class LeaderboardIdentityTests: XCTestCase {
    func testProfitPerWeekBoardOnlyRanksPlayersWhoCount() {
        let me = LeaderboardSubmission(playerID: "me", name: "Me", week: 3, netWorth: 500, tradingResult: 5)
        let others = [
            LeaderboardSubmission(playerID: "a", name: "Ann", week: 40, netWorth: 100, tradingResult: 1, weekProfit: 900),
            LeaderboardSubmission(playerID: "b", name: "Bob", week: 40, netWorth: 900, tradingResult: 1, weekProfit: 100),
            LeaderboardSubmission(playerID: "c", name: "Cy", week: 3, netWorth: 9000, tradingResult: 1)
        ]
        let board = Leaderboards.view(.weekProfit, me: me, others: others)
        XCTAssertEqual(board.top.map(\.id), ["a", "b"])
        XCTAssertNil(board.you)
        XCTAssertEqual(LeaderboardKind.allCases.first, .weekProfit)
        var counted = me
        counted.weekProfit = 500
        XCTAssertEqual(Leaderboards.view(.weekProfit, me: counted, others: others).you?.rank, 2)
    }

    func testEveryRowKeepsItsOwnPlayerIDWhateverTheOrder() {
        let me = LeaderboardSubmission(playerID: "me", name: "Me", week: 3, netWorth: 500, tradingResult: 5)
        let others = [
            LeaderboardSubmission(playerID: "a", name: "Ann", week: 3, netWorth: 900, tradingResult: 1),
            LeaderboardSubmission(playerID: "b", name: "Bob", week: 3, netWorth: 100, tradingResult: 50),
            LeaderboardSubmission(playerID: "c", name: "Cy", week: 3, netWorth: 700, tradingResult: 9)
        ]
        let worth = Leaderboards.view(.netWorth, me: me, others: others)
        XCTAssertEqual(worth.top.map { $0.id }, ["a", "c", "me", "b"])
        let trading = Leaderboards.view(.tradingResult, me: me, others: others.reversed())
        XCTAssertEqual(trading.top.map { $0.id }, ["b", "c", "me", "a"])
        for entry in worth.top + trading.top {
            let source = (others + [me]).first { $0.playerID == entry.id }
            XCTAssertEqual(source?.name, entry.name)
        }
        XCTAssertEqual(worth.top.filter { $0.isYou }.map { $0.id }, ["me"])
    }
}
