import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
import Simulation

final class WorldAliveTests: XCTestCase {
    private func engine(trade: String = "grocery") throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 777)
        let id = ScenarioTests.start(&e, trade)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].openedWeek = s.week - 50
            s.companies[i].set("lastW", .object(["cogs": .number(4000), "units": .number(100), "cap": .number(200)]))
        }
        return (e, id)
    }

    private func messages(_ e: GameEngine, _ id: Int, containing text: String) -> [Message] {
        e.state.messages.filter { $0.companyID == id && $0.title.contains(text) }
    }

    private func newState() throws -> GameEngine { try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5) }

    func testTheRecapIsEmptyUntilSomethingHappens() throws {
        let e = try newState()
        XCTAssertNil(e.worldRecap(friends: []))
    }

    func testTheRecapPicksTheBiggestPriceMoveACompetitorAndAFriend() throws {
        var e = try newState()
        e.update { s, _, _ in
            s.rest["xch"] = .object(["i": .object([
                "A": .object(["n": "Alpha", "k": "srv", "c": 110, "pc": 100]),
                "B": .object(["n": "Beta", "k": "com", "c": 97, "pc": 100]),
                "C": .object(["n": "Gamma", "k": "srv", "c": 101, "pc": 100]),
            ])])
            MarketEvents.log(&s, .competitorLaunch, title: "Brook Cafe opens a new store", detail: "Next to My Cafe in Leeds.", companyID: nil, tone: "bad")
        }
        let now = Date().timeIntervalSince1970
        let friends = [WorldRecapFriend(id: "f1", kind: "joined", text: "Ana joined Ledger.", at: now - 3600),
                       WorldRecapFriend(id: "f2", kind: "levelUp", text: "Ben reached level 7.", at: now - 86_400 * 2),
                       WorldRecapFriend(id: "f3", kind: "levelUp", text: "Old news.", at: now - 86_400 * 30)]
        let card = try XCTUnwrap(e.worldRecap(friends: friends, now: Date(timeIntervalSince1970: now)))
        XCTAssertEqual(card.lines.map { $0.id }, ["price", "rival", "friend"])
        XCTAssertEqual(card.lines[0].text, "Alpha rose 10% on the exchange.")
        XCTAssertEqual(card.lines[1].text, "A competitor opened a new store. Next to My Cafe in Leeds.")
        XCTAssertFalse(card.lines.contains { $0.text.contains("Brook") }, "a competitor's name is never shown, it can be another player")
        XCTAssertEqual(card.lines[2].text, "Ben reached level 7.", "a level-up beats a newer join, and old news is left out")
        XCTAssertEqual(card.home, .news)
    }

    func testTheRecapIsOneDismissableCardPerWeekAndOnlyCompetitorsPointToStats() throws {
        var e = try newState()
        e.update { s, _, _ in
            MarketEvents.log(&s, .competitorLaunch, title: "Brook Cafe opens a new store", detail: "Next to My Cafe in Leeds.", companyID: nil, tone: "bad")
        }
        let card = try XCTUnwrap(e.worldRecap(friends: []))
        XCTAssertEqual(card.lines.count, 1)
        XCTAssertEqual(card.home, .stats)
        e.dismissWorldRecap()
        XCTAssertNil(e.worldRecap(friends: []), "dismissed for this week")
        XCTAssertEqual(WorldRecap.dismissedWeek(e.state), e.state.week)
        e.update { s, _, _ in
            s.week += 1
            MarketEvents.log(&s, .competitorLaunch, title: "Dale Cafe opens a new store", detail: "Next to My Cafe in Leeds.", companyID: nil, tone: "bad")
        }
        XCTAssertNotNil(e.worldRecap(friends: []), "a new week brings a new card")
    }

    func testFriendNewsOutsideTheWindowOrEmptyIsIgnored() {
        let now = 1_000_000.0
        XCTAssertNil(WorldRecap.friendLine([], now: now))
        XCTAssertNil(WorldRecap.friendLine([WorldRecapFriend(id: "a", kind: "levelUp", text: "Late.", at: now - 86_400 * 8)], now: now))
        XCTAssertNil(WorldRecap.friendLine([WorldRecapFriend(id: "a", kind: "levelUp", text: "", at: now)], now: now))
        XCTAssertEqual(WorldRecap.friendLine([WorldRecapFriend(id: "a", kind: "tradeMilestone", text: "A.", at: now - 10),
                                              WorldRecapFriend(id: "b", kind: "tradeMilestone", text: "B.", at: now - 5)], now: now)?.text, "B.")
    }
}
