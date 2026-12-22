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
        XCTAssertEqual(levels, Array(2...14) + Array(16...22), "one feature per level from level 2, level 15 opens nothing")
        XCTAssertEqual(Set(FeatureUnlocks.table.map { $0.feature }).union(FeatureUnlocks.startingFeatures), Set(LevelFeature.allCases), "every feature has one row or opens at the start")
        XCTAssertTrue(Set(FeatureUnlocks.table.map { $0.feature }).isDisjoint(with: FeatureUnlocks.startingFeatures))
        XCTAssertLessThanOrEqual(FeatureUnlocks.highestLevel, LevelCurve.maxLevel)
        for r in FeatureUnlocks.table {
            XCTAssertFalse(r.title.isEmpty, r.feature.rawValue)
            XCTAssertFalse(r.gives.isEmpty, r.feature.rawValue)
            XCTAssertEqual(LevelGates.unlocks(atLevel: r.level).map { $0.feature }, FeatureUnlocks.table.filter { $0.level == r.level }.map { $0.feature })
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
        XCTAssertEqual(FeatureUnlocks.nextUnlock(e.state)?.feature, .marketing)
        XCTAssertEqual(LevelGates.nextLocked(e.state), .marketing)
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

    func testGatesFollowTheirFeature() throws {
        var e = try fresh()
        XCTAssertFalse(Gates.isOpen(.marketing, e.state, data: e.data))
        XCTAssertFalse(Gates.isOpen(.reviews, e.state, data: e.data))
        XCTAssertEqual(Gates.visibility(.marketing, e.state, data: e.data), .locked("Unlocks at level 2"))
        XCTAssertEqual(Gates.visibility(.luxury, e.state, data: e.data), .hidden, "far-off locks stay out of the way")
        give(&e, xp: PlayerLevel.threshold(2))
        XCTAssertTrue(Gates.isOpen(.marketing, e.state, data: e.data))
        XCTAssertFalse(Gates.isOpen(.reviews, e.state, data: e.data))
        XCTAssertEqual(Gate.atlas.lockText, Gate.insurance.lockText)
        XCTAssertEqual(LevelGates.visibility(.auctions, e.state), .hidden)
        XCTAssertEqual(LevelGates.visibility(.store, e.state), .locked("Unlocks at level \(LevelGates.level(.store))"))
        give(&e, xp: PlayerLevel.threshold(LevelGates.level(.auctions) - 1))
        XCTAssertEqual(LevelGates.visibility(.auctions, e.state), .locked("Unlocks at level \(LevelGates.level(.auctions))"))
        XCTAssertEqual(LevelGates.visibility(.insurance, e.state), .open)
        XCTAssertEqual(LevelGates.visibility(.rivals, e.state), .hidden)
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
        before(.marketing, .store)
        before(.management, .phone)
        before(.phone, .auctions)
        before(.newCompany, .group)
        before(.store, .marketplace)
        before(.ventures, .franchise)
        before(.bigTrades, .chain)
        XCTAssertEqual(Array(order.prefix(3)), [.marketing, .store, .management])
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
        for r in rungs.dropFirst().prefix(FeatureUnlocks.highestLevel - 1) { XCTAssertEqual(r.unlocks.count, r.level == 15 ? 0 : 1, "level \(r.level)") }
    }

    func testALevelThatOpensNothingStaysOnTheLadderAndAnnouncesNothing() throws {
        XCTAssertTrue(LevelGates.unlocks(atLevel: 15).isEmpty)
        XCTAssertTrue(LevelGates.ladder().contains { $0.level == 15 })
        var e = try fresh()
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(14)) }
        for n in e.pendingNotices() { e.markNoticeSeen(id: n.id) }
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(15) - PlayerLevel.threshold(14)) }
        XCTAssertEqual(PlayerLevel.info(e.state).level, 15)
        XCTAssertTrue(e.pendingNotices().isEmpty)
        XCTAssertEqual(LevelGates.nextLocked(e.state), .bigTrades)
    }

    func testChainComesBeforeFranchiseAndAbroad() {
        XCTAssertLessThan(LevelGates.level(.chain), LevelGates.level(.franchise))
        XCTAssertLessThan(LevelGates.level(.franchise), LevelGates.level(.abroad))
        XCTAssertLessThan(LevelGates.level(.marketing), LevelGates.level(.management), "the ladder asks for an ad before a manager")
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
        XCTAssertEqual(e.pendingNotices().map { $0.id }, ["level.marketing", "level.store"])
        e.markNoticeSeen(id: "level.marketing")
        XCTAssertEqual(e.pendingNotices().map { $0.id }, ["level.store"])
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
        XCTAssertEqual(road.first?.id, "gate.phone")
        XCTAssertEqual(road.count, FeatureUnlocks.table.filter { $0.level > 4 }.count)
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
        XCTAssertEqual(listed.count, FeatureUnlocks.table.count)
        XCTAssertEqual(Set(listed), Set(LevelFeature.allCases).subtracting(FeatureUnlocks.startingFeatures))
    }

    func testANewPlayerStartsWithNothingOpenAndOnlyTheNextUnlockShowsALock() throws {
        let e = try fresh()
        XCTAssertEqual(PlayerLevel.info(e.state).level, 1)
        let shown: [LevelFeature] = LevelFeature.allCases.filter { !FeatureUnlocks.opensAtStart($0) && LevelGates.visibility($0, e.state) != .hidden }
        XCTAssertEqual(shown, [.marketing])
        XCTAssertEqual(LevelGates.visibility(.marketing, e.state), .locked("Unlocks at level 2"))
    }

    func testEveryFeatureHasAShortHintAndTheTabsAndAppsComeOneAtATime() {
        for r in FeatureUnlocks.table {
            XCTAssertFalse(r.hint.isEmpty, r.feature.rawValue)
            XCTAssertLessThanOrEqual(r.hint.count, 60, r.feature.rawValue)
        }
        let early: [LevelFeature] = FeatureUnlocks.table.prefix(6).map { $0.feature }
        XCTAssertEqual(early, [.marketing, .store, .management, .phone, .insurance, .auctions])
        XCTAssertEqual(FeatureUnlocks.unlockLevel(.auctions), 7)
    }

    func testTheNextUnlockMovesOnWhenALevelIsReached() throws {
        var e = try fresh()
        give(&e, xp: PlayerLevel.threshold(5))
        XCTAssertEqual(LevelGates.visibility(.phone, e.state), .open)
        XCTAssertEqual(LevelGates.visibility(.suppliers, e.state), .open)
        XCTAssertEqual(LevelGates.visibility(.insurance, e.state), .locked("Unlocks at level 6"))
        XCTAssertEqual(LevelGates.visibility(.auctions, e.state), .hidden)
        e.update { s, _, _ in s.rest[FeatureUnlocks.allOpenKey] = .bool(true) }
        for f in LevelFeature.allCases { XCTAssertEqual(LevelGates.visibility(f, e.state), .open, f.rawValue) }
    }
}
