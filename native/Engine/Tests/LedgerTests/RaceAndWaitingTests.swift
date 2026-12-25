import XCTest
import Simulation

final class RaceAndWaitingTests: XCTestCase {
    func testAWaitingFriendSaysHowFarTheyAre() {
        let f = WaitingFriend(playerID: "1", name: "Sara Berg", weeks: 18, needWeeks: 26, days: 5, needDays: 7)
        XCTAssertEqual(f.line, "Sara Berg, your friend, is not counted yet: 18 of 26 game weeks, 5 of 7 days.")
    }

    func testMovesThisMonthAreNamedOnlyWhenThePlaceChanged() {
        XCTAssertEqual(FriendRace.movedThisMonth(2), "Up 2 places this month")
        XCTAssertEqual(FriendRace.movedThisMonth(-1), "Down 1 place this month")
        XCTAssertNil(FriendRace.movedThisMonth(0))
        XCTAssertNil(FriendRace.movedThisMonth(nil))
    }

    func testARaceRowSaysHowManyWeeksWereGrown() {
        XCTAssertEqual(RaceEntry(id: "a", name: "A", growth: 0.1, weeks: 31).grewLine, "Grew 31 weeks")
        XCTAssertNil(RaceEntry(id: "a", name: "A", growth: 0.1).grewLine)
    }

    func testMoneyBoughtWithGoldDoesNotCountInTheRace() throws {
        XCTAssertEqual(FriendRace.growth(base: 1_000, now: 1_650, bought: 500), 0.1)
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7)
        XCTAssertEqual(MoneyPacks.bought(e.state), 0)
        let paid = try XCTUnwrap(e.claimMoneyPack(MoneyPacks.packs[0].id, claimID: "one"))
        XCTAssertNil(e.claimMoneyPack(MoneyPacks.packs[0].id, claimID: "one"))
        XCTAssertEqual(MoneyPacks.bought(e.state), paid)
        e.claimMoneyPack(MoneyPacks.free.id, claimID: "two")
        XCTAssertEqual(MoneyPacks.bought(e.state), paid)
    }

    func testAStakeCanBeJoinedOnceWhileOpenAndSettledOnce() {
        var s = RaceStake(week: 1, stake: 10, entrants: 0, gold: 0, joined: false, open: true, paid: false, names: [])
        XCTAssertTrue(s.canJoin)
        XCTAssertFalse(s.canSettle)
        s.joined = true; s.entrants = 3; s.gold = 30
        XCTAssertFalse(s.canJoin)
        XCTAssertTrue(s.canSettle)
        XCTAssertEqual(s.standing, "You are in. 30 gold from 3 players.")
        s.paid = true
        XCTAssertFalse(s.canSettle)
    }
}
