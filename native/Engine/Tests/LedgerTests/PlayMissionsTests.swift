import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class PlayMissionsTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    private func game(seed: Int = 77, ladder: Bool = true) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 6_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
            if ladder { PlayerGoals.startLadder(&s) } else { s.rest["ldr"] = nil }
        }
        return (e, id)
    }

    private let day0 = 740_000

    func testAGoalNeverAsksForNextToNothing() throws {
        let (base, id) = try game()
        var e = base
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].activity.total["rev"] = 0.01
        }
        for p in PlayMissions.Period.allCases {
            for d in PlayMissions.available(p, e.state, e.data) where d.metric == "rev" {
                let asked: Double = d.days * PlayMissions.dailyTakings(e.state, e.data, d.scope) * PlayMissions.headroom(d)
                XCTAssertGreaterThanOrEqual(asked, PlayMissions.smallestAmount, d.id)
            }
            XCTAssertFalse(PlayMissions.available(p, e.state, e.data).isEmpty)
        }
        let nothing = try XCTUnwrap(PlayMissions.pool(.day).first { $0.metric == "rev" && $0.scope == "all" } ?? PlayMissions.pool(.day).first { $0.metric == "rev" })
        var closed = e
        closed.update { s, _, _ in s.companies.removeAll() }
        XCTAssertFalse(PlayMissions.isWorthAsking(nothing, closed.state, closed.data))
    }

    func testPoolsAreLongAndEveryEntryIsValid() throws {
        let (e, _) = try game()
        let metrics: Set<String> = ["rev", "profit", "mkt", "hire", "mgr", "cos", "loans", "recv", "cmp", "nw"]
        for p in PlayMissions.Period.allCases {
            var ids: Set<String> = []
            for d in PlayMissions.pool(p) {
                XCTAssertTrue(ids.insert(d.id).inserted, d.id)
                XCTAssertTrue(metrics.contains(d.metric), d.id)
                XCTAssertTrue(d.trades.allSatisfy { e.data.catalog[$0] != nil }, d.id)
                XCTAssertTrue(d.features.allSatisfy { LevelFeature(rawValue: $0) != nil }, d.id)
                XCTAssertFalse(d.title.isEmpty)
                if d.metric == "rev" || d.metric == "profit" { XCTAssertGreaterThan(d.days, 0, d.id) } else { XCTAssertGreaterThan(d.target, 0, d.id) }
            }
            XCTAssertGreaterThan(PlayMissions.pool(p).filter { $0.tier == .easy }.count, 20)
            XCTAssertGreaterThan(PlayMissions.pool(p).filter { $0.tier == .hard }.count, 20)
        }
    }

    func testNetWorthGoalIsOnlyGivenWhenADayOfProfitCanReachIt() throws {
        var (e, id) = try game()
        func offered() -> Bool { PlayMissions.available(.day, e.state, e.data).contains { $0.metric == "nw" } }
        XCTAssertFalse(offered())
        e.update { s, _, _ in
            if let i = s.companyIndex(id) {
                s.companies[i].openedWeek = s.week - 2
                s.companies[i].activity.total["rev"] = 1_000_000_000
            }
        }
        XCTAssertTrue(offered())
    }

    func testMoneyGoalsAreMarkedAsMoney() throws {
        let row: JSONValue = .object(["id": .string("x"), "t": .string("hard"), "rk": .string("nw|all"), "n": .number(5), "x": .number(1), "c": .number(0)])
        XCTAssertTrue(PlayMissions.view(row, .day, carried: false).money)
        let count: JSONValue = .object(["id": .string("y"), "t": .string("easy"), "rk": .string("hire|all"), "n": .number(5), "x": .number(1), "c": .number(0)])
        XCTAssertFalse(PlayMissions.view(count, .day, carried: false).money)
    }

    func testDrawIsTheSameForOnePlayerAndDayButDiffersAcrossPlayersAndDays() throws {
        let (e, _) = try game()
        func ids(_ key: String, _ day: Int) -> [String] { PlayMissions.draw(.day, e.state, e.data, index: day, key: key).map { $0.id } }
        XCTAssertEqual(ids("player-a", day0), ids("player-a", day0))
        XCTAssertEqual(ids("player-a", day0 + 1), ids("player-a", day0 + 1))
        let players: Set<[String]> = Set((0..<30).map { ids("player-\($0)", day0) })
        XCTAssertGreaterThan(players.count, 15)
        let days: Set<[String]> = Set((0..<30).map { ids("player-a", day0 + $0) })
        XCTAssertGreaterThan(days.count, 15)
    }

    func testEveryPeriodHasTheRightEasyAndHardCount() throws {
        let (e, _) = try game()
        for p in PlayMissions.Period.allCases {
            for k in 0..<20 {
                let set: [PlayMissions.Def] = PlayMissions.draw(p, e.state, e.data, index: day0 + k, key: "k\(k)")
                XCTAssertEqual(set.filter { $0.tier == .easy }.count, p.easyCount, "\(p)")
                XCTAssertEqual(set.filter { $0.tier == .hard }.count, p.hardCount, "\(p)")
                XCTAssertEqual(Set(set.map { $0.id }).count, set.count)
                XCTAssertEqual(set.count, 3)
                XCTAssertEqual(set.last?.tier, .hard)
            }
        }
    }

    func testNeverDrawsLockedFeaturesOrTradesThePlayerDoesNotRun() throws {
        let (e, _) = try game()
        XCTAssertFalse(e.levelOpen(.newCompany))
        for p in PlayMissions.Period.allCases {
            for k in 0..<120 {
                for d in PlayMissions.draw(p, e.state, e.data, index: day0 + k, key: "who\(k % 7)") {
                    XCTAssertTrue(d.trades.allSatisfy { $0 == "cafe" }, d.id)
                    XCTAssertTrue(d.families.allSatisfy { $0 == "venue" }, d.id)
                    XCTAssertTrue(d.features.allSatisfy { $0 == "marketing" }, "\(d.id) needs \(d.features), locked or not yet sensible")
                    XCTAssertFalse(PlayMissions.entry(d, e.state, e.data, e.homeCurrency)["ti"].string.contains("{"), d.id)
                }
            }
        }
    }

    func testOpenedFeaturesAndOwnedTradesCanBeDrawn() throws {
        var (e, _) = try game(ladder: false)
        e.update { s, data, ctx in
            _ = CompanySetup.create(&s, tradeID: "barber", cityID: s.player.cityID, data: data, context: ctx)
            for c in s.companies.indices { s.companies[c].status = .open }
        }
        var trades: Set<String> = []
        var features: Set<String> = []
        for k in 0..<300 {
            for d in PlayMissions.draw(.day, e.state, e.data, index: day0 + k, key: "p\(k)") {
                trades.formUnion(d.trades); features.formUnion(d.features)
            }
        }
        XCTAssertTrue(trades.isSubset(of: ["cafe", "barber"]), "\(trades)")
        XCTAssertTrue(trades.contains("barber"))
        XCTAssertTrue(features.contains("marketing"))
    }

    func testNothingIsDrawnWithoutAnOpenCompany() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 5)
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: day0) }
        XCTAssertTrue(PlayMissions.entries(e.state, .day, today: day0).isEmpty)
    }

    func testRewardsAreXPAndALittleGoldAndGrowWithDifficultyAndPeriod() {
        for p in PlayMissions.Period.allCases {
            XCTAssertLessThan(PlayMissions.rewardXP(p, .easy), PlayMissions.rewardXP(p, .hard))
            XCTAssertLessThanOrEqual(PlayMissions.rewardGold(p, .easy), PlayMissions.rewardGold(p, .hard))
            XCTAssertLessThanOrEqual(PlayMissions.rewardGold(p, .hard), 4, "gold stays small")
        }
        XCTAssertLessThan(PlayMissions.rewardXP(.day, .hard), PlayMissions.rewardXP(.week, .easy))
    }

    func testNoGoalCountsClicksDaysOrAnswers() {
        let counters: Set<String> = ["advance", "weeks", "decision", "event", "answered"]
        for p in PlayMissions.Period.allCases {
            XCTAssertTrue(PlayMissions.pool(p).allSatisfy { !counters.contains($0.metric) })
        }
    }

    func testPlayingMovesProgressAndASetStaysFixedForTheDay() throws {
        var (e, _) = try game()
        let today: Int = SeasonCatalog.today()
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: today, key: "p1") }
        let first: [String] = PlayMissions.entries(e.state, .day, today: today).map { $0.missionID }
        XCTAssertEqual(first.count, 3)
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: today) }
        XCTAssertEqual(PlayMissions.entries(e.state, .day, today: today).map { $0.missionID }, first)
        for _ in 0..<14 { e.nextDay(); for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) } }
        XCTAssertEqual(PlayMissions.entries(e.state, .day, today: today).map { $0.missionID }, first)
        XCTAssertGreaterThan(PlayMissions.reading("rev|trade:cafe", e.state, e.data), 0)
        XCTAssertEqual(PlayMissions.reading("rev|trade:barber", e.state, e.data), 0)
    }

    func testClaimPaysOnceAndOnlyWhenFinished() throws {
        var (e, _) = try game()
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: day0, key: "p2") }
        let entry: PlayMissions.Entry = try XCTUnwrap(PlayMissions.entries(e.state, .day, today: day0).first)
        XCTAssertEqual(e.claimMission(.day, id: entry.missionID), .notReady)
        e.update { s, _, _ in
            var root: JSONValue = s.rest[PlayMissions.storeKey] ?? .null
            var list: [JSONValue] = root["d"]["l"].array
            list[0]["x"] = list[0]["n"]
            var set: JSONValue = root["d"]
            set["l"] = .array(list)
            root["d"] = set
            s.rest[PlayMissions.storeKey] = root
        }
        XCTAssertEqual(PlayMissions.ready(e.state, today: day0).count, 1)
        let cash0: Double = e.state.cash
        let xp0: Int = e.playerLevel.xp
        guard case .claimed(_, let xp, let gold) = e.claimMission(.day, id: entry.missionID) else { return XCTFail("not claimed") }
        XCTAssertEqual(xp, entry.xp); XCTAssertEqual(gold, entry.gold)
        XCTAssertEqual(e.playerLevel.xp, xp0 + xp)
        XCTAssertEqual(e.state.cash, cash0, accuracy: 0.001, "goals never pay game cash")
        XCTAssertEqual(e.claimMission(.day, id: entry.missionID), .notReady)
        XCTAssertTrue(PlayMissions.ready(e.state, today: day0).isEmpty)
    }

    func testFinishedUnclaimedMissionsCarryToTheNextDay() throws {
        var (e, _) = try game()
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: day0, key: "p3") }
        e.update { s, _, _ in
            var root: JSONValue = s.rest[PlayMissions.storeKey] ?? .null
            var set: JSONValue = root["d"]
            var list: [JSONValue] = set["l"].array
            guard list.count > 1 else { return }
            list[1]["x"] = list[1]["n"]
            set["l"] = .array(list)
            root["d"] = set
            s.rest[PlayMissions.storeKey] = root
        }
        let drawn: [PlayMissions.Entry] = PlayMissions.entries(e.state, .day, today: day0)
        guard drawn.count > 1 else { return XCTFail("no daily missions drawn") }
        let id: String = drawn[1].missionID
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: day0 + 1, key: "p3") }
        let next: [PlayMissions.Entry] = PlayMissions.entries(e.state, .day, today: day0 + 1)
        XCTAssertTrue(next.contains { $0.missionID == id && $0.carried && $0.ready })
        guard case .claimed = e.claimMission(.day, id: id) else { return XCTFail("carried mission not claimable") }
    }

    func testCarriedMissionClaimsWhenTodaysCopyIsAlreadyClaimed() throws {
        var (e, _) = try game()
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: day0, key: "p4") }
        let id: String = try XCTUnwrap(PlayMissions.entries(e.state, .day, today: day0).first).missionID
        e.update { s, _, _ in
            var root: JSONValue = s.rest[PlayMissions.storeKey] ?? .null
            var set: JSONValue = root["d"]
            var list: [JSONValue] = set["l"].array
            list[0]["x"] = list[0]["n"]
            var carried: JSONValue = list[0]
            list[0]["c"] = .number(1)
            carried["c"] = .number(0)
            set["l"] = .array(list)
            set["k"] = .array([carried])
            root["d"] = set
            s.rest[PlayMissions.storeKey] = root
        }
        let shown: [PlayMissions.Entry] = PlayMissions.entries(e.state, .day, today: day0).filter { $0.missionID == id }
        XCTAssertEqual(Set(shown.map { $0.id }).count, shown.count)
        XCTAssertEqual(PlayMissions.ready(e.state, today: day0).filter { $0.missionID == id }.count, 1)
        guard case .claimed = e.claimMission(.day, id: id) else { return XCTFail("carried copy not claimable") }
        XCTAssertTrue(PlayMissions.ready(e.state, today: day0).filter { $0.missionID == id }.isEmpty)
        XCTAssertEqual(e.claimMission(.day, id: id), .notReady)
    }

    func testNewDayDoesNotRedrawACarriedMission() throws {
        var (e, _) = try game()
        e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: day0, key: "p5") }
        e.update { s, _, _ in
            var root: JSONValue = s.rest[PlayMissions.storeKey] ?? .null
            var set: JSONValue = root["d"]
            set["l"] = .array(set["l"].array.map { (x: JSONValue) -> JSONValue in var y: JSONValue = x; y["x"] = y["n"]; return y })
            root["d"] = set
            s.rest[PlayMissions.storeKey] = root
        }
        for k in 1...20 {
            e.update { s, d, c in PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: day0 + k, key: "p5") }
            let ids: [String] = PlayMissions.entries(e.state, .day, today: day0 + k).map { $0.missionID }
            XCTAssertEqual(Set(ids).count, ids.count, "day \(k)")
        }
    }
}
