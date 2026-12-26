import XCTest
import GameCore
@testable import Businesses
import Simulation

final class LevelGatesTests: XCTestCase {
    private func fresh() throws -> GameEngine { try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5) }

    private func give(_ e: inout GameEngine, xp: Int) {
        e.update { s, _, _ in
            var v = s.rest["lvl"] ?? .object([:])
            v["xp"] = .number(Double(xp))
            s.rest["lvl"] = v
        }
    }

    func testTheTableOpensAtMostOneFeaturePerLevelInOrder() {
        let levels: [Int] = FeatureUnlocks.table.map { $0.level }
        XCTAssertEqual(levels, [2, 3, 4, 5, 6, 7, 9, 11, 14, 16, 18, 19, 21, 22], "one feature per level, never more than two empty levels between them")
        XCTAssertEqual(Set(FeatureUnlocks.table.map { $0.feature }).union(FeatureUnlocks.startingFeatures), Set(LevelFeature.allCases), "every feature has one row or opens at the start")
        XCTAssertTrue(Set(FeatureUnlocks.table.map { $0.feature }).isDisjoint(with: FeatureUnlocks.startingFeatures))
        XCTAssertLessThanOrEqual(FeatureUnlocks.highestLevel, LevelCurve.maxLevel)
        for r in FeatureUnlocks.table {
            XCTAssertFalse(r.title.isEmpty, r.feature.rawValue)
            XCTAssertFalse(r.gives.isEmpty, r.feature.rawValue)
            XCTAssertEqual(LevelGates.unlocks(atLevel: r.level).map { $0.feature }, FeatureUnlocks.listed.filter { $0.level == r.level }.map { $0.feature })
        }
    }

    func testANewPlayerHasOnlyTheCoreOpen() throws {
        let e = try fresh()
        for f in LevelFeature.allCases where !FeatureUnlocks.opensAtStart(f) {
            XCTAssertFalse(LevelGates.isOpen(f, e.state), f.rawValue)
            XCTAssertEqual(LevelGates.lockLine(f), "Unlocks at level \(LevelGates.level(f))")
        }
        for f in FeatureUnlocks.startingFeatures { XCTAssertTrue(LevelGates.isOpen(f, e.state), f.rawValue) }
        for g in Gate.allCases where g.feature == nil { XCTAssertTrue(Gates.isOpen(g, e.state, data: e.data), g.rawValue) }
        XCTAssertEqual(FeatureUnlocks.nextUnlock(e.state)?.feature, .store)
        XCTAssertEqual(LevelGates.nextLocked(e.state), .store)
    }

    func testEachLevelOpensItsFeatureAndNothingAfterIt() throws {
        var e = try fresh()
        for r in FeatureUnlocks.table {
            give(&e, xp: PlayerLevel.threshold(r.level) - 1)
            XCTAssertFalse(FeatureUnlocks.isUnlocked(r.feature, e.state), "\(r.feature) one XP short")
            give(&e, xp: PlayerLevel.threshold(r.level))
            XCTAssertTrue(FeatureUnlocks.isUnlocked(r.feature, e.state), r.feature.rawValue)
            for later in FeatureUnlocks.table where later.level > r.level { XCTAssertFalse(FeatureUnlocks.isUnlocked(later.feature, e.state), later.feature.rawValue) }
        }
        XCTAssertNil(FeatureUnlocks.nextUnlock(e.state))
    }

    func testTheAppsThatRunACompanyOpenFromTheStart() throws {
        let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5, story: .fresh, tradeID: "cafe")
        let apps: [LevelFeature] = [.phone, .marketing, .management, .insurance, .marketplace, .airStay]
        for f in apps {
            XCTAssertTrue(FeatureUnlocks.isUnlocked(f, e.state), f.rawValue)
            XCTAssertEqual(FeatureUnlocks.visibility(f, e.state), .open, f.rawValue)
            XCTAssertEqual(FeatureUnlocks.launcherVisibility(f, e.state), .open, f.rawValue)
            XCTAssertNil(FeatureUnlocks.refusal(f, e.state), f.rawValue)
            XCTAssertFalse(LevelGates.title(f).isEmpty, f.rawValue)
            XCTAssertNotEqual(LevelGates.title(f), f.rawValue)
            XCTAssertFalse(FeatureUnlocks.row(f).hint.isEmpty, f.rawValue)
        }
        for r in FeatureUnlocks.startingRows { XCTAssertFalse(r.hint.isEmpty, r.feature.rawValue) }
        for g in [Gate.marketing, .management, .insurance, .atlas, .marketplace, .airstay] { XCTAssertEqual(Gates.visibility(g, e.state, data: e.data), .open, g.rawValue) }
        XCTAssertFalse(e.unlockRoadmap().contains { item in apps.contains { item.id == "gate." + $0.rawValue } })
        XCTAssertTrue(e.pendingNotices().isEmpty)
    }

    func testAPlayerWhoWasToldOfAnAppThatNowOpensAtStartKeepsItQuietly() throws {
        var e = try fresh()
        e.update { s, _, _ in s.rest["lvl"] = .object(["xp": .number(Double(PlayerLevel.threshold(2))), "seen": .array(["level.marketing"])]) }
        XCTAssertTrue(LevelGates.isOpen(.marketing, e.state))
        XCTAssertEqual(e.pendingNotices().map { $0.id }, ["level.store"])
    }

    func testABrandNewCompanyHasSomethingToDoInEachOpenApp() throws {
        let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5, story: .fresh, tradeID: "cafe")
        let id: Int = try XCTUnwrap(e.state.companies.first { $0.status.isLive }?.id)
        XCTAssertFalse(try XCTUnwrap(e.coverageOverview(companyID: id)).policies.isEmpty)
        XCTAssertFalse(e.adviserChoices(companyID: id, kind: .insurer).isEmpty && e.adviserChoices(companyID: id, kind: .law).isEmpty)
        XCTAssertTrue(e.pendingUnlocks().isEmpty)
        XCTAssertTrue(e.pendingNotices().isEmpty)
    }

    func testGatesFollowTheirFeature() throws {
        var e = try fresh()
        XCTAssertFalse(Gates.isOpen(.reviews, e.state, data: e.data))
        XCTAssertFalse(Gates.isOpen(.rivals, e.state, data: e.data))
        XCTAssertEqual(Gates.visibility(.luxury, e.state, data: e.data), .hidden, "far-off locks stay out of the way")
        XCTAssertEqual(LevelGates.visibility(.store, e.state), .locked("Unlocks at level 2"))
        XCTAssertEqual(LevelGates.visibility(.auctions, e.state), .hidden)
        give(&e, xp: PlayerLevel.threshold(2))
        XCTAssertEqual(LevelGates.visibility(.store, e.state), .open)
        XCTAssertEqual(LevelGates.visibility(.auctions, e.state), .locked("Unlocks at level 3"))
        XCTAssertEqual(LevelGates.visibility(.rivals, e.state), .hidden)
        XCTAssertEqual(Gate.atlas.lockText, Gate.insurance.lockText)
    }

    func testNoAppOpensLaterThanItDidBeforeTheCompanyAppsWereOpened() {
        let before: [LevelFeature: Int] = [.store: 3, .auctions: 7, .rivals: 8, .newCompany: 9, .group: 10, .rankings: 11, .research: 12,
                                           .weeklyPlan: 14, .bigTrades: 16, .chain: 17, .franchise: 18, .jointVentures: 19, .abroad: 21, .luxury: 22]
        XCTAssertEqual(FeatureUnlocks.table.map { $0.feature }.filter { $0 != .chain },
                       before.sorted { $0.value < $1.value }.map { $0.key }.filter { $0 != .chain }, "the order stays; only the second location moved")
        for r in FeatureUnlocks.table { XCTAssertLessThanOrEqual(r.level, before[r.feature] ?? 0, r.feature.rawValue) }
    }

    func testProgressCountsExperienceTowardTheLevel() throws {
        var e = try fresh()
        give(&e, xp: PlayerLevel.threshold(LevelGates.level(.abroad)) / 2)
        XCTAssertFalse(LevelGates.isOpen(.abroad, e.state))
        XCTAssertEqual(LevelGates.progress(.abroad, e.state).fraction, 0.5, accuracy: 0.001)
        give(&e, xp: PlayerLevel.threshold(LevelGates.level(.abroad)))
        XCTAssertTrue(LevelGates.isOpen(.abroad, e.state))
        XCTAssertEqual(LevelGates.progress(.abroad, e.state).xpToGo, 0)
    }

    func testTheTableTeachesTheGameInOrder() {
        let order: [LevelFeature] = FeatureUnlocks.table.map { $0.feature }
        func before(_ a: LevelFeature, _ b: LevelFeature) { XCTAssertLessThan(LevelGates.level(a), LevelGates.level(b), "\(a) before \(b)") }
        before(.store, .auctions)
        before(.newCompany, .group)
        before(.ventures, .franchise)
        before(.newCompany, .chain)
        before(.chain, .group)
        XCTAssertEqual(Array(order.prefix(3)), [.store, .auctions, .rivals])
        XCTAssertEqual(order.last, .luxury)
        XCTAssertEqual(FeatureUnlocks.startingElements, ["Home", "Next day", "One company"])
    }

    func testEveryElementTheAppGatesHasARow() {
        let elements: [LevelFeature] = [.research, .store, .phone, .rankings, .marketplace, .insurance, .weeklyPlan,
                                        .invest, .airStay, .group, .ventures, .marketing, .management]
        for f in elements { XCTAssertTrue(FeatureUnlocks.table.contains { $0.feature == f } || FeatureUnlocks.opensAtStart(f), f.rawValue) }
        XCTAssertEqual(FeatureUnlocks.row(.research).title, "Market research")
        XCTAssertNil(Gate.bank.feature)
        XCTAssertEqual(Gate.group.feature, .group)
        XCTAssertEqual(Gate.airstay.feature, .airStay)
    }

    func testAFreshGameOpensNothingButTheCore() throws {
        let e = try fresh()
        XCTAssertTrue(e.pendingNotices().isEmpty)
        for f in LevelFeature.allCases where !FeatureUnlocks.opensAtStart(f) { XCTAssertFalse(LevelGates.isOpen(f, e.state), f.rawValue) }
        let rungs: [LevelGates.Rung] = LevelGates.ladder()
        XCTAssertTrue(rungs[0].unlocks.isEmpty, "level 1 unlocks nothing: Home, Next day and one company are the start")
        for r in rungs.dropFirst().prefix(FeatureUnlocks.highestLevel - 1) { XCTAssertEqual(r.unlocks.count, FeatureUnlocks.listed.contains { $0.level == r.level } ? 1 : 0, "level \(r.level)") }
    }

    func testALevelThatOpensNothingStaysOnTheLadderAndAnnouncesNothing() throws {
        XCTAssertTrue(LevelGates.unlocks(atLevel: 8).isEmpty)
        XCTAssertTrue(LevelGates.ladder().contains { $0.level == 8 })
        var e = try fresh()
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(7)) }
        for n in e.pendingNotices() { e.markNoticeSeen(id: n.id) }
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(8) - PlayerLevel.threshold(7)) }
        XCTAssertEqual(PlayerLevel.info(e.state).level, 8)
        XCTAssertTrue(e.pendingNotices().isEmpty)
        XCTAssertEqual(LevelGates.nextLocked(e.state), .rankings)
    }

    func testASecondLocationOpensAtLevelSixAndNoOtherUnlockMoves() throws {
        XCTAssertEqual(LevelGates.level(.chain), 6)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: FeatureUnlocks.table.map { ($0.feature, $0.level) }),
                       [.store: 2, .auctions: 3, .rivals: 4, .newCompany: 5, .chain: 6, .group: 7, .rankings: 9, .research: 11,
                        .weeklyPlan: 14, .bigTrades: 16, .franchise: 18, .jointVentures: 19, .abroad: 21, .luxury: 22])
        XCTAssertEqual(FeatureUnlocks.table.map { $0.level }, FeatureUnlocks.table.map { $0.level }.sorted(), "the ladder reads from the lowest level up")
        XCTAssertEqual(LevelGates.ladder().first { $0.level == 6 }?.unlocks.map { $0.feature }, [.chain])
        var e = try fresh()
        give(&e, xp: PlayerLevel.threshold(5))
        XCTAssertFalse(LevelGates.isOpen(.chain, e.state))
        XCTAssertEqual(LevelGates.nextLocked(e.state), .chain)
        XCTAssertEqual(LevelGates.visibility(.chain, e.state), .locked("Unlocks at level 6"))
        give(&e, xp: PlayerLevel.threshold(6))
        XCTAssertTrue(LevelGates.isOpen(.chain, e.state))
    }

    func testChainComesBeforeFranchiseAndAbroad() {
        XCTAssertLessThan(LevelGates.level(.chain), LevelGates.level(.franchise))
        XCTAssertLessThan(LevelGates.level(.franchise), LevelGates.level(.abroad))
    }

    func testTheProfileKeepsTheHigherLevelAcrossSaves() throws {
        var low = try fresh()
        give(&low, xp: 40)
        var high = try fresh()
        give(&high, xp: PlayerLevel.threshold(5))
        let profile: ProfileProgress = PlayerLevel.profile(of: high.state)
        low.update { s, _, _ in PlayerLevel.adopt(&s, profile: profile) }
        XCTAssertEqual(PlayerLevel.info(low.state).level, 5)
        high.update { s, _, _ in PlayerLevel.adopt(&s, profile: ProfileProgress(xp: 10, seen: nil)) }
        XCTAssertEqual(PlayerLevel.info(high.state).xp, PlayerLevel.threshold(5), "a lower profile never lowers a save")
    }

    func testAnUnlockIsAnnouncedOnceAndSavedLevelsStartSeen() throws {
        var e = try fresh()
        XCTAssertTrue(e.pendingNotices().isEmpty)
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(3)) }
        XCTAssertEqual(e.pendingNotices().map { $0.id }, ["level.store", "level.auctions"])
        e.markNoticeSeen(id: "level.store")
        XCTAssertEqual(e.pendingNotices().map { $0.id }, ["level.auctions"])
        var other = try fresh()
        other.update { s, _, _ in PlayerLevel.adopt(&s, profile: ProfileProgress(xp: PlayerLevel.threshold(3), seen: nil)) }
        XCTAssertTrue(other.pendingNotices().isEmpty, "a level earned elsewhere is not announced again in a new game")
    }

    func testAFeatureAnnouncedUnderOlderRulesStaysOpen() throws {
        var e = try fresh()
        e.update { s, _, _ in s.rest["lvl"] = .object(["xp": .number(0), "seen": .array(["level.chain"])]) }
        XCTAssertTrue(LevelGates.isOpen(.chain, e.state))
        XCTAssertFalse(LevelGates.isOpen(.franchise, e.state))
    }

    func testAnOldSaveWithoutTheLadderIsNeverGated() throws {
        var e = try fresh()
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(4)); s.rest["ldr"] = nil }
        for f in LevelFeature.allCases { XCTAssertTrue(LevelGates.isOpen(f, e.state), f.rawValue) }
        for g in Gate.allCases { XCTAssertEqual(Gates.visibility(g, e.state, data: e.data), .open, g.rawValue) }
        XCTAssertTrue(e.pendingNotices().isEmpty)
        XCTAssertTrue(e.unlockRoadmap().isEmpty)
    }

    func testTheRoadmapListsLockedFeaturesInLevelOrder() throws {
        var e = try fresh()
        give(&e, xp: PlayerLevel.threshold(4))
        let road = e.unlockRoadmap()
        XCTAssertEqual(road.first?.id, "gate.newCompany")
        XCTAssertEqual(road.count, FeatureUnlocks.listed.filter { $0.level > 4 }.count)
        XCTAssertEqual(road.first?.condition, "Unlocks at level 5")
        XCTAssertEqual(road.first?.detail, "\(PlayerLevel.threshold(5) - PlayerLevel.threshold(4)) XP to go")
    }

    func testTheLadderListsEveryLevelWithItsXPAndEveryFeatureExactlyOnce() {
        let rungs: [LevelGates.Rung] = LevelGates.ladder()
        XCTAssertEqual(rungs.map { $0.level }, Array(1...(LevelGates.highestUnlockLevel + 1)))
        for r in rungs {
            XCTAssertEqual(r.xpRequired, PlayerLevel.threshold(r.level))
            if r.level > 1 { XCTAssertEqual(r.xpFromPrevious, r.xpRequired - rungs[r.level - 2].xpRequired) }
        }
        let listed: [LevelFeature] = rungs.flatMap { $0.unlocks.map { $0.feature } }
        XCTAssertEqual(listed.count, FeatureUnlocks.listed.count)
        XCTAssertEqual(Set(listed), Set(LevelFeature.allCases).subtracting(FeatureUnlocks.startingFeatures).subtracting(FeatureUnlocks.laterRows.keys))
    }

    func testANewPlayerStartsWithNothingOpenAndOnlyTheNextUnlockShowsALock() throws {
        let e = try fresh()
        XCTAssertEqual(PlayerLevel.info(e.state).level, 1)
        let shown: [LevelFeature] = LevelFeature.allCases.filter { !FeatureUnlocks.opensAtStart($0) && LevelGates.visibility($0, e.state) != .hidden }
        XCTAssertEqual(shown, [.store])
        XCTAssertEqual(LevelGates.visibility(.store, e.state), .locked("Unlocks at level 2"))
    }

    func testEveryFeatureHasAShortHintAndTheTabsAndAppsComeOneAtATime() {
        for r in FeatureUnlocks.table {
            XCTAssertFalse(r.hint.isEmpty, r.feature.rawValue)
            XCTAssertLessThanOrEqual(r.hint.count, 60, r.feature.rawValue)
        }
        let early: [LevelFeature] = FeatureUnlocks.table.prefix(6).map { $0.feature }
        XCTAssertEqual(early, [.store, .auctions, .rivals, .newCompany, .chain, .group])
        XCTAssertEqual(FeatureUnlocks.unlockLevel(.auctions), 3)
    }

    func testTheNextUnlockMovesOnWhenALevelIsReached() throws {
        var e = try fresh()
        give(&e, xp: PlayerLevel.threshold(6))
        XCTAssertEqual(LevelGates.visibility(.newCompany, e.state), .open)
        XCTAssertEqual(LevelGates.visibility(.suppliers, e.state), .open)
        XCTAssertEqual(LevelGates.visibility(.group, e.state), .locked("Unlocks at level 7"))
        XCTAssertEqual(LevelGates.visibility(.rankings, e.state), .hidden)
        e.update { s, _, _ in s.rest[FeatureUnlocks.allOpenKey] = .bool(true) }
        for f in LevelFeature.allCases { XCTAssertEqual(LevelGates.visibility(f, e.state), .open, f.rawValue) }
    }
}
