import XCTest
import GameCore
import Finance
import Businesses
import SaveSystem
import OnlineLogic
@testable import Simulation

final class AccountSyncTests: XCTestCase {
    private func snapshot(week: Int, cash: Double = 1_000) -> AccountSnapshot {
        AccountSnapshot(currency: "NOK", cash: cash, netWorth: cash * 2, gameWeek: week)
    }

    func testTheSnapshotCarriesTheOneAccountFigures() throws {
        var e = try ScenarioTests.engine("NO", seed: 11)
        _ = ScenarioTests.start(&e, "cafe", name: "Sync Cafe")
        e.update { s, _, _ in
            s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "flour"), quantity: 40, unitCost: 12, countryCode: "NO")
            s.tax.pending = 3_200
            s.bills.wageShortfalls[1] = 700
        }
        let snap = try XCTUnwrap(e.accountSnapshot())
        XCTAssertEqual(snap.currency, "NOK")
        XCTAssertEqual(snap.cash, (e.state.cash * 100).rounded() / 100, accuracy: 0.001)
        XCTAssertEqual(snap.gameWeek, e.state.week)
        XCTAssertEqual(snap.taxOwed, 3_200, accuracy: 0.001)
        XCTAssertEqual(snap.wageShortfall, 700, accuracy: 0.001)
        XCTAssertEqual(snap.graceWeek, 0)
        XCTAssertEqual(snap.loanCount, e.state.loans.count)
        XCTAssertEqual(snap.loanTotal, e.state.loans.reduce(0) { $0 + $1.balance }, accuracy: 0.01)
        XCTAssertEqual(snap.netWorth, Valuation.netWorth(e.state, trades: e.data.catalog).total, accuracy: 0.01)
        let flour = snap.holdings.filter { $0.kind == "stockLot" && $0.good == "flour" }
        XCTAssertTrue(flour.contains { $0.quantity == 40 })
        XCTAssertEqual(flour.reduce(0.0) { $0 + Double($1.quantity ?? 0) },
                       e.state.marketStockQuantity(of: e.state.playerOwner, good: GoodID(rawValue: "flour"), countryCode: "NO"), accuracy: 1)
        XCTAssertTrue(snap.holdings.contains { $0.kind != "stockLot" })
        XCTAssertEqual(Set(snap.holdings.map { "\($0.kind):\($0.id)" }).count, snap.holdings.count)
        XCTAssertLessThanOrEqual(snap.holdings.count, AccountSnapshot.holdingLimit)
    }

    func testGraceWeekCountsTheWeeksLeftAndNeverPassesFour() throws {
        var e = try ScenarioTests.engine("NO", seed: 12)
        e.update { s, _, _ in Banking.startGrace(&s) }
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).graceWeek, 4)
        e.update { s, _, _ in s.week += 3 }
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).graceWeek, 1)
        e.update { s, _, _ in s.week += 1 }
        XCTAssertEqual(try XCTUnwrap(e.accountSnapshot()).graceWeek, 0)
    }

    func testASaveStampedBeforeTheNewModelNeverProducesASnapshot() throws {
        var e = try ScenarioTests.engine("NO", seed: 13)
        e.update { s, _, _ in s.rest[StateKey.saveVersion] = .number(Double(NativeSaveFormat.baseVersion - 1)) }
        XCTAssertNil(e.accountSnapshot())
        e.update { s, _, _ in s.rest[StateKey.saveVersion] = .number(Double(NativeSaveFormat.currentVersion)) }
        XCTAssertNotNil(e.accountSnapshot())
    }

    func testHoldingsFitTheServerRules() throws {
        var e = try ScenarioTests.engine("NO", seed: 14)
        e.update { s, _, _ in
            s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "bad good!"), quantity: 5, unitCost: 1, countryCode: "NO")
            s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "wheat"), quantity: 5, unitCost: 1, countryCode: "NO")
        }
        let snap = try XCTUnwrap(e.accountSnapshot())
        XCTAssertNil(snap.holdings.first { $0.good == "bad good!" })
        XCTAssertNotNil(snap.holdings.first { $0.good == "wheat" })
        for row in snap.holdings {
            XCTAssertTrue(AssetKind.allCases.map(\.rawValue).contains(row.kind))
            XCTAssertEqual(row.kind == "stockLot", row.good != nil)
            XCTAssertGreaterThanOrEqual(row.value, 0)
        }
    }

    func testTheWireCarriesEveryServerField() {
        let snap = AccountSnapshot(currency: "NOK", cash: 5, netWorth: 9, loanTotal: 2, loanCount: 1, taxOwed: 3, wageShortfall: 4, graceWeek: 2, gameWeek: 7,
                                   holdings: [AccountHolding(kind: "stockLot", id: 3, good: "flour", quantity: 8, value: 6), AccountHolding(kind: "plot", id: 4)])
        XCTAssertEqual(Set(AccountSyncWire.account(snap).keys), ["currency", "cash", "netWorth", "loanTotal", "loanCount", "taxOwed", "wageShortfall", "graceWeek", "gameWeek", "ack"])
        let rows = AccountSyncWire.holdings(snap)
        XCTAssertEqual(rows[0]["good"], .string("flour"))
        XCTAssertNil(rows[1]["good"])
    }

    func testAWeekPlayedQueuesTheSnapshotAndAcceptingClearsIt() {
        var state = AccountSyncState()
        XCTAssertTrue(state.wantsSnapshot(trigger: .weekPlayed, gameWeek: 3, now: 0))
        XCTAssertTrue(state.offer(snapshot(week: 3)))
        XCTAssertEqual(state.due(now: 0)?.gameWeek, 3)
        let sent = snapshot(week: 3)
        state.settle(.accepted, sent: sent, now: 10, random: 1)
        XCTAssertNil(state.pending)
        XCTAssertEqual(state.acceptedWeek, 3)
        XCTAssertFalse(state.offer(sent))
    }

    func testAStaleWeekIsNeverOfferedAndAServerStaleAnswerDropsIt() {
        var state = AccountSyncState()
        state.offer(snapshot(week: 9))
        state.settle(.accepted, sent: snapshot(week: 9), now: 1, random: 1)
        XCTAssertFalse(state.wantsSnapshot(trigger: .weekPlayed, gameWeek: 8, now: 2))
        XCTAssertFalse(state.offer(snapshot(week: 8)))
        XCTAssertTrue(state.offer(snapshot(week: 10)))
        state.settle(.stale, sent: snapshot(week: 10), now: 3, random: 1)
        XCTAssertNil(state.pending)
        XCTAssertEqual(state.refusedStale, 1)
        XCTAssertEqual(state.acceptedWeek, 9)
    }

    func testOfflineKeepsOnlyTheNewestSnapshotAndRetriesWithBackoff() {
        var state = AccountSyncState()
        state.offer(snapshot(week: 4))
        state.settle(.unreachable, sent: snapshot(week: 4), now: 100, random: 1)
        XCTAssertNil(state.due(now: 100))
        XCTAssertNotNil(state.pending)
        XCTAssertEqual(state.attempts, 1)
        let firstWait = state.notBefore - 100
        XCTAssertEqual(firstWait, AccountSyncState.retryBackoff.ceiling(attempt: 0), accuracy: 0.001)
        XCTAssertTrue(state.offer(snapshot(week: 5)))
        XCTAssertFalse(state.offer(snapshot(week: 4)))
        XCTAssertEqual(state.pending?.gameWeek, 5)
        XCTAssertNil(state.due(now: 100 + firstWait - 1))
        XCTAssertEqual(state.due(now: 100 + firstWait)?.gameWeek, 5)
        state.settle(.unreachable, sent: snapshot(week: 5), now: 200, random: 1)
        XCTAssertGreaterThan(state.notBefore - 200, firstWait)
        state.settle(.accepted, sent: snapshot(week: 5), now: 300, random: 1)
        XCTAssertEqual(state.attempts, 0)
        XCTAssertNil(state.pending)
    }

    func testARefusedSnapshotIsDroppedAndAnAcceptedSendDoesNotClearANewerOne() {
        var state = AccountSyncState()
        state.offer(snapshot(week: 2))
        state.settle(.rejected, sent: snapshot(week: 2), now: 1, random: 1)
        XCTAssertNil(state.pending)
        XCTAssertEqual(state.refusedInvalid, 1)
        state.offer(snapshot(week: 6))
        state.settle(.accepted, sent: snapshot(week: 5), now: 2, random: 1)
        XCTAssertEqual(state.pending?.gameWeek, 6)
        XCTAssertEqual(state.acceptedWeek, 5)
    }

    func testBackgroundSyncsWaitAMinuteUnlessSomethingIsPending() {
        var state = AccountSyncState()
        state.offer(snapshot(week: 1))
        state.settle(.accepted, sent: snapshot(week: 1), now: 1_000, random: 1)
        XCTAssertFalse(state.wantsSnapshot(trigger: .backgrounded, gameWeek: 1, now: 1_010))
        XCTAssertTrue(state.wantsSnapshot(trigger: .backgrounded, gameWeek: 1, now: 1_000 + AccountSyncState.minimumGapBetweenBackgroundSyncs))
        state.offer(snapshot(week: 2))
        XCTAssertTrue(state.wantsSnapshot(trigger: .backgrounded, gameWeek: 2, now: 1_010))
    }

    func testTheStateSurvivesBeingSavedAndLoaded() throws {
        var state = AccountSyncState()
        state.offer(snapshot(week: 4))
        state.settle(.unreachable, sent: snapshot(week: 4), now: 5, random: 0.5)
        let again = try JSONDecoder().decode(AccountSyncState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(again, state)
    }
}
