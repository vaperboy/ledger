import XCTest
import GameCore
import LateGame
@testable import Businesses
@testable import Simulation

final class LateGameTests: XCTestCase {
    private func game(companies: Int, protected: Bool = false) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Kari Nordmann", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Kaffe", tutorial: false)
        e.update { s, _, _ in
            let first = s.companies[0]
            for n in 1..<max(1, companies) {
                var copy = first
                copy.raw["id"] = .number(Double(5000 + n))
                s.companies.append(copy)
            }
            for i in s.companies.indices {
                s.companies[i].status = .open
                var activity = s.companies[i].activity
                activity.startWeek()
                activity.add("wages", 40_000)
                activity.add("rent", 10_000)
                activity.add("cogs", 999_999)
                s.companies[i].activity = activity
            }
            if !protected { s.week = 20 }
        }
        return e
    }

    private func charged(_ e: inout GameEngine) -> Double {
        e.update { s, _, _ in CompanyCosts.groupOverhead(&s, companyIndex: 0) }
        return e.state.companies[0].num(CompanyCosts.groupCostKey)
    }

    func testRateFollowsTheOwnerRule() {
        XCTAssertEqual(GroupCostRule.rate(companies: 5), 0)
        XCTAssertEqual(GroupCostRule.rate(companies: 10), 0)
        XCTAssertEqual(GroupCostRule.rate(companies: 20), 0.02, accuracy: 1e-9)
        XCTAssertEqual(GroupCostRule.rate(companies: 60), 0.06, accuracy: 1e-9)
        XCTAssertEqual(GroupCostRule.rate(companies: 200), 0.06, accuracy: 1e-9)
    }

    func testFiveTwentyAndSixtyCompanies() throws {
        for (count, expected) in [(5, 0.0), (20, 1_000.0), (60, 3_000.0)] {
            var e = try game(companies: count)
            e.update { s, _, _ in s.rest[GameState.lateKey] = .object(["gs": 0, "grown": true]) }
            XCTAssertEqual(charged(&e), expected, accuracy: 1, "\(count) companies")
            XCTAssertEqual(e.groupCost.companies, count)
        }
    }

    func testOldSaveGetsAMessageAndPhasesInOverThirtyDays() throws {
        var e = try game(companies: 20)
        XCTAssertNil(e.state.rest[GameState.lateKey])
        XCTAssertEqual(charged(&e), 0)
        e.sweepLateGame()
        XCTAssertEqual(e.state.messages.filter { $0.title == "Running a large group now costs more" }.count, 1)
        XCTAssertEqual(e.state.groupCostRate, 0)
        e.update { s, _, _ in s.week += 2; s.day += 1 }
        XCTAssertEqual(e.state.groupCostRate, 0.01, accuracy: 1e-9)
        e.update { s, _, _ in s.week += 3 }
        e.sweepLateGame()
        XCTAssertEqual(e.state.groupCostRate, 0.02, accuracy: 1e-9)
        XCTAssertEqual(e.state.messages.filter { $0.title == "Running a large group now costs more" }.count, 1)
    }

    func testSmallOldSaveHasNoMessageAndNoCharge() throws {
        var e = try game(companies: 5)
        e.sweepLateGame()
        XCTAssertTrue(e.state.messages.allSatisfy { $0.title != "Running a large group now costs more" })
        XCTAssertEqual(charged(&e), 0)
        XCTAssertEqual(e.groupCost.weeklyExtra, 0)
    }

    func testChargeSurvivesSaving() throws {
        var e = try game(companies: 12)
        e.sweepLateGame()
        let data = try JSONEncoder().encode(e.state)
        XCTAssertEqual(try JSONDecoder().decode(GameState.self, from: data).rest[GameState.lateKey], e.state.rest[GameState.lateKey])
    }

    func testProtectionEndsOnDaySixtyOrLevelTen() throws {
        XCTAssertTrue(NewPlayerRule.isProtected(playerDay: 59, level: 9))
        XCTAssertFalse(NewPlayerRule.isProtected(playerDay: 60, level: 1))
        XCTAssertFalse(NewPlayerRule.isProtected(playerDay: 0, level: 10))
        var e = try game(companies: 1, protected: true)
        XCTAssertTrue(e.newPlayerProtection.active)
        XCTAssertEqual(e.newPlayerProtection.daysLeft, 60)
        e.update { s, _, _ in s.week = 9 }
        XCTAssertFalse(e.newPlayerProtection.active)
        e.update { s, _, _ in s.week = 0; s.sweepLateGame(level: 10) }
        XCTAssertFalse(e.state.newPlayerProtection)
    }

    func testReservedCustomersLiftOnlyWhatOthersTake() throws {
        var e = try game(companies: 1, protected: true)
        func customers() throws -> DemandResult {
            var out: DemandResult?
            e.update { s, data, _ in
                let co = s.companies[0]
                out = DemandModel.compute(co, data.catalog[co.type]!, World(state: s, data: data))
            }
            return try XCTUnwrap(out)
        }
        PlayerDemand.provider = ActivePlayerCounts(counts: ["NO": 0])
        defer { PlayerDemand.provider = nil }
        let protected = try customers()
        XCTAssertGreaterThan(try XCTUnwrap(protected.part("reserved customers")), 1)
        e.update { s, _, _ in s.rest[GameState.lateKey] = .object(["grown": true]) }
        let open = try customers()
        XCTAssertNil(open.part("reserved customers"))
        XCTAssertGreaterThan(protected.customers, open.customers)
    }

    func testServerNumbersMatchTheTuning() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../supabase/migrations/0310_late_game_rules.sql").standardized
        let sql = try String(contentsOf: root, encoding: .utf8)
        let t = LateTuning.bundled
        var expected: [String: Int] = [
            "new.days": t.newPlayer.days, "new.level": t.newPlayer.level, "new.resaleDays": t.newPlayer.starterResaleDays,
            "lm.stageDays": t.landmarks.stageDays, "lm.windowDays": t.landmarks.supplierWindowDays,
            "lm.largeCompanies": t.landmarks.largeGroupCompanies,
            "lm.materialPercent": Int(t.landmarks.materialShare * 100), "lm.largePercent": Int(t.landmarks.largeGroupShare * 100),
            "lm.newPercent": Int(t.landmarks.newPlayerShare * 100), "lm.onePercent": Int(t.landmarks.oneSupplierShare * 100),
            "ev.hostDays": t.events.hostEveryDays, "ev.cityWeek": t.events.cityPerWeek, "ev.openDays": t.events.openStandsDays,
            "ev.stadiumAbove": t.events.stadiumAboveStands, "ev.minDays": t.events.minDaysAhead, "ev.maxDays": t.events.maxDaysAhead,
            "sp.min": t.sponsor.min, "sp.max": t.sponsor.max, "sp.pairMonth": t.sponsor.pairMonth, "sp.receiveMonth": t.sponsor.receiveMonth,
            "sp.newReceiveMonth": t.sponsor.newReceiveMonth, "sp.returnDays": t.sponsor.returnDays,
            "help.sponsor": t.help.sponsorPoints, "help.stand": t.help.standPoints, "help.buy": t.help.buyPoints, "help.buyMin": t.help.buyMinimum,
            "help.pairMonth": t.help.pairMonth, "help.windowDays": t.help.windowDays,
        ]
        for (kind, k) in t.landmarks.kinds {
            expected["lm.\(kind).price"] = k.price
            expected["lm.\(kind).stages"] = k.stages
            expected["lm.\(kind).upkeep"] = k.upkeepMonth
        }
        for (kind, k) in t.events.kinds {
            expected["ev.\(kind).cost"] = k.cost
            expected["ev.\(kind).stands"] = k.stands
        }
        for (key, value) in expected {
            XCTAssertTrue(sql.contains("('\(key)', \(value))"), "\(key) \(value)")
        }
    }

    func testLandmarkStagesSuppliersAndUpkeep() {
        for kind in LandmarkKindID.allCases {
            XCTAssertGreaterThan(LandmarkRules.price(kind), 1_000_000_000)
            XCTAssertEqual((0..<LandmarkRules.stages(kind)).reduce(0) { $0 + LandmarkRules.stageCost(kind, stage: $1) }, LandmarkRules.price(kind))
        }
        let big = LandmarkRules.Supplier(companies: 30, newPlayer: false)
        let small = LandmarkRules.Supplier(companies: 2, newPlayer: false)
        let new = LandmarkRules.Supplier(companies: 1, newPlayer: true)
        XCTAssertEqual(LandmarkRules.room(for: small, needed: 1000, taken: .init(), daysOpen: 0), 500)
        XCTAssertEqual(LandmarkRules.room(for: big, needed: 1000, taken: .init(total: 600, fromLargeGroups: 600, fromEstablished: 600), daysOpen: 0), 0)
        XCTAssertEqual(LandmarkRules.room(for: small, needed: 1000, taken: .init(total: 900, fromEstablished: 900), daysOpen: 0), 0)
        XCTAssertEqual(LandmarkRules.room(for: new, needed: 1000, taken: .init(total: 900, fromEstablished: 900), daysOpen: 0), 100)
        XCTAssertEqual(LandmarkRules.room(for: new, needed: 1000, taken: .init(), daysOpen: 14), 0)
        XCTAssertEqual(LandmarkRules.importFills(needed: 1000, taken: 400, daysOpen: 14), 600)
        XCTAssertLessThan(LandmarkRules.effect(.stadium, upkeepPaid: false), LandmarkRules.effect(.stadium, upkeepPaid: true))
    }

    func testEventSponsorAndHelpLimits() {
        XCTAssertEqual(EventRules.hostRefusal(.tradeFair, stands: 10, daysAhead: 7, daysSinceLastHosted: 27, cityEventsThatWeek: 0, cityHasStadium: false), .tooSoon)
        XCTAssertEqual(EventRules.hostRefusal(.tradeFair, stands: 30, daysAhead: 7, daysSinceLastHosted: nil, cityEventsThatWeek: 0, cityHasStadium: false), .needsStadium)
        XCTAssertNil(EventRules.hostRefusal(.tradeFair, stands: 30, daysAhead: 7, daysSinceLastHosted: nil, cityEventsThatWeek: 2, cityHasStadium: true))
        XCTAssertEqual(EventRules.standRefusal(isHost: false, hasStand: false, taken: 0, stands: 5, newPlayer: false, daysAhead: 7), .newFirst)
        XCTAssertNil(EventRules.standRefusal(isHost: false, hasStand: false, taken: 0, stands: 5, newPlayer: true, daysAhead: 7))
        XCTAssertEqual(EventRules.standFee(cost: 1000, stands: 4, newPlayer: true, repaid: 0), 0)
        XCTAssertEqual(EventRules.standFee(cost: 1000, stands: 4, newPlayer: false, repaid: 900), 100)
        XCTAssertEqual(EventRules.standFee(cost: 1000, stands: 4, newPlayer: false, repaid: 1000), 0)
        XCTAssertEqual(SponsorRules.refusal(.init(amount: 20_000, linkedAccount: true)), .linkedAccount)
        XCTAssertEqual(SponsorRules.refusal(.init(amount: 2_000_001, recipientNewPlayer: true)), .recipientLimit)
        XCTAssertEqual(SponsorRules.refusal(.init(amount: 20_000, recipientSponsoredSponsor: true)), .moneyBack)
        XCTAssertNil(SponsorRules.refusal(.init(amount: 20_000)))
        XCTAssertEqual(HelpRules.points(.stand, helpedIsNew: true, ownAccount: false, friends: false, sameDevice: false, moneyCameBack: false, pairPointsThisMonth: 20), 10)
        XCTAssertEqual(HelpRules.points(.stand, helpedIsNew: true, ownAccount: false, friends: true, sameDevice: false, moneyCameBack: false, pairPointsThisMonth: 0), 0)
    }
}

final class LateGameBalanceTests: XCTestCase {
    private func play(_ late: [String: JSONValue]?, week: Int, days: Int, seed: Int = 11) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Kari Nordmann", seed: seed, story: .fresh, tradeID: "cafe", companyName: "Kaffe", tutorial: false)
        e.update { s, _, _ in
            s.week = week
            if let late { s.rest[GameState.lateKey] = .object(late) }
        }
        e.playDaysAttended(days)
        return e
    }

    func testNormalPlayerUnderTenCompaniesIsUntouched() throws {
        let normal = try play(["grown": true], week: 20, days: 90)
        let exempt = try play(["grown": true, "gs": -999], week: 20, days: 90)
        XCTAssertEqual(normal.state.cash, exempt.state.cash)
        XCTAssertEqual(normal.state.companies.map(\.activity), exempt.state.companies.map(\.activity))
        XCTAssertTrue(normal.state.companies.allSatisfy { $0.num(CompanyCosts.groupCostKey) == 0 })
        XCTAssertEqual(normal.state.groupCostRate, 0)
    }

    func testNewPlayerRulesNeverCostAndStopAfterSixtyDays() throws {
        var protected = 0.0, grown = 0.0, better = 0
        for seed in 11...15 {
            let with = try play(nil, week: 0, days: 56, seed: seed).state.companies[0].activity.total["rev"] ?? 0
            let without = try play(["grown": true], week: 0, days: 56, seed: seed).state.companies[0].activity.total["rev"] ?? 0
            protected += with
            grown += without
            if with > without { better += 1 }
        }
        XCTAssertGreaterThanOrEqual(protected, grown * 0.999)
        XCTAssertGreaterThanOrEqual(better, 4)
        let old = try play(nil, week: 20, days: 56)
        let oldGrown = try play(["grown": true], week: 20, days: 56)
        XCTAssertEqual(old.state.cash, oldGrown.state.cash)
    }

    func testCityEffectsAndMuseumRules() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Kari Nordmann", seed: 3)
        XCTAssertEqual(e.cityEventFootfall("NO.oslo"), 1)
        e.rememberCityEffects("NO.oslo", CityEffectInputs(stadiumUpkeepPaid: true, bridgeUpkeepPaid: false, airportUpkeepPaid: true, eventToday: true))
        XCTAssertEqual(e.cityEventFootfall("NO.oslo"), 1.05 * 1.06 * 1.02, accuracy: 1e-9)
        XCTAssertEqual(CityEffectRules.deliveryTimeFactor(e.cityEffects("NO.oslo")), 1 - 0.25 * 0.25, accuracy: 1e-9)
        e.update { s, _, _ in s.day += 1 }
        XCTAssertEqual(e.cityEventFootfall("NO.oslo"), 1.05, accuracy: 1e-9)
        XCTAssertFalse(MuseumRules.canOpen(hasGallery: false, pieces: 9))
        XCTAssertTrue(MuseumRules.canOpen(hasGallery: true, pieces: 3))
        XCTAssertEqual(MuseumRules.themes(kinds: ["art", "art", "car", "art", "car"]), ["art"])
        XCTAssertFalse(e.setMuseumHome("b1"))
    }
}

final class LateGameDeliveryTests: XCTestCase {
    func testDeliveredGoodsLeaveTheStockOnce() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Kari Nordmann", seed: 5)
        e.update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "steel"), quantity: 30, unitCost: 1, countryCode: "NO") }
        XCTAssertEqual(e.state.stockHeld(of: GoodID(rawValue: "steel")), 30)
        XCTAssertTrue(e.removeDeliveredGoods("steel", quantity: 10, delivery: "k1"))
        XCTAssertFalse(e.removeDeliveredGoods("steel", quantity: 10, delivery: "k1"))
        XCTAssertEqual(e.state.stockHeld(of: GoodID(rawValue: "steel")), 20)
    }
}
