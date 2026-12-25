import XCTest
import Businesses
import Simulation
@testable import Ledger

final class RankWeekTests: XCTestCase {
    func testPlacesMovedComesOnlyFromAStoredRankOfAnEarlierWeek() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "rank-week-tests"))
        defaults.removePersistentDomain(forName: "rank-week-tests")
        XCTAssertNil(RankWeek.moved(.netWorth, scope: .global, week: 1, rank: 17, defaults: defaults))
        XCTAssertEqual(RankWeek.moved(.netWorth, scope: .global, week: 2, rank: 14, defaults: defaults), 3)
        XCTAssertEqual(RankWeek.moved(.netWorth, scope: .global, week: 2, rank: 15, defaults: defaults), 2)
        XCTAssertEqual(RankWeek.words(3, count: 20), "Up 3 places this week")
        XCTAssertEqual(RankWeek.words(-1, count: 20), "Down 1 place this week")
        XCTAssertEqual(RankWeek.words(nil, count: 1), "of 1 player")
    }
}

final class RankFriendsTests: XCTestCase {
    private func row(_ id: String) -> LeaderboardSubmission {
        LeaderboardSubmission(playerID: id, name: id, week: 1, netWorth: 1, tradingResult: 0)
    }

    func testTheServerFriendListIsUsedWhenThereIsOne() {
        XCTAssertEqual(RankWeek.friendRows(all: [row("a")], ids: ["a"], server: [row("a"), row("far")]).map(\.playerID), ["a", "far"])
        XCTAssertEqual(RankWeek.friendRows(all: [row("a"), row("x")], ids: ["a"], server: nil).map(\.playerID), ["a"])
    }

    func testTheServerChangeWinsOverTheStoredOne() {
        XCTAssertEqual(RankWeek.playerMoved(server: 2, stored: 5), 2)
        XCTAssertEqual(RankWeek.playerMoved(server: nil, stored: 5), 5)
    }
}

@MainActor
final class RankPageTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheTopTabsAreTheOnlyChoiceOfPlace() throws {
        XCTAssertEqual(RankView.allCases.map(\.rawValue), ["Nearby", "Country", "World", "Friends"])
        XCTAssertEqual(RankView.allCases.map(\.scope), [.city, .country, .global, .friends])
        XCTAssertEqual(RankView.nearby.line, "In your city")
        XCTAssertEqual(RankView.world.line, "In the whole world")
        XCTAssertFalse(try source("Features/Rankings/RankingsBoards.swift").contains("board-scope-"))
    }

    func testAChosenTabLeavesTheHelpersBoard() {
        let selection = PhoneTabSelection(.board)
        selection.boardHelpful = true
        selection.openBoard()
        XCTAssertFalse(selection.boardHelpful)
        XCTAssertEqual(selection.tab, .board)
    }

    func testTheBoardChoicesArePlainAndNeverScrollSideways() throws {
        XCTAssertEqual(RankPick.allCases.map(\.title), ["Profit", "Richest", "Shares", "Helpers"])
        XCTAssertEqual(RankPick.allCases.compactMap(\.kind), [.weekProfit, .netWorth, .tradingResult])
        XCTAssertFalse(try source("Features/Rankings/RankingsBoards.swift").contains("ScrollView(.horizontal)"))
    }

    func testAnEmptyBoardSaysSo() {
        XCTAssertEqual(RankBoardNotice.of(rows: 0, count: 0, hasYou: false, friendsView: false, friendCount: 0), .empty)
        XCTAssertEqual(RankBoardNotice.of(rows: 1, count: 1, hasYou: true, friendsView: false, friendCount: 0), .alone)
        XCTAssertEqual(RankBoardNotice.of(rows: 1, count: 1, hasYou: false, friendsView: false, friendCount: 0), .quiet)
        XCTAssertEqual(RankBoardNotice.of(rows: 5, count: 5, hasYou: true, friendsView: false, friendCount: 0), .quiet)
    }

    func testThePlaceSaysWhenYouJoin() {
        XCTAssertEqual(RankJoin.line(weeksLeft: 12, daysLeft: 0), "You join this board in 12 game weeks")
        XCTAssertEqual(RankJoin.line(weeksLeft: 1, daysLeft: 3), "You join this board in 1 game week and 3 days")
        XCTAssertNil(RankJoin.line(weeksLeft: 0, daysLeft: 0))
        XCTAssertNil(RankJoin.line(weeksLeft: nil, daysLeft: nil))
    }

    func testTheHallOfFameLineSaysHowToGetIn() {
        XCTAssertEqual(RankingRecordsSummary.hallLine(title: "Entrepreneur", inHall: false), "Your title: Entrepreneur. Reach Mogul (level 40) to get in.")
        XCTAssertEqual(RankingRecordsSummary.hallLine(title: "Mogul", inHall: true), "Your title: Mogul. You are in the Hall of Fame.")
    }

    func testTheLoadingShapeIsFlatAndTheOldBoardStays() throws {
        let boards = try source("Features/Rankings/RankingsBoards.swift")
        XCTAssertFalse(boards.contains("MBSkeletonCard"))
        XCTAssertFalse(boards.contains("loaded = false"))
        XCTAssertFalse(try source("Features/Rankings/HelpfulRanking.swift").contains("MBSkeletonCard"))
    }
}
