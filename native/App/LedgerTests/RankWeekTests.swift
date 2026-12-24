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
