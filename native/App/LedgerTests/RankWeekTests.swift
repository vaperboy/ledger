import XCTest
import Businesses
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
