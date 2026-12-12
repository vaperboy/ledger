import XCTest
import OnlineLogic
import Simulation
@testable import Ledger

@MainActor
final class AccountSyncCoordinatorTests: XCTestCase {
    private final class FakeService: AccountSyncService, @unchecked Sendable {
        var replies: [Result<AccountSyncReceipt, Error>] = []
        private(set) var sent: [AccountSnapshot] = []

        func syncPlayerAccount(_ snapshot: AccountSnapshot) async throws -> AccountSyncReceipt {
            sent.append(snapshot)
            return try (replies.isEmpty ? .success(AccountSyncReceipt(accepted: true, stale: false, holdings: snapshot.holdings.count)) : replies.removeFirst()).get()
        }
    }

    private final class Clock: @unchecked Sendable {
        var now: Double = 1_000
    }

    private func makeCoordinator(clock: Clock, online: Bool = true) -> AccountSyncCoordinator {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("account-sync-" + UUID().uuidString, isDirectory: true)
        let coordinator = AccountSyncCoordinator(store: AccountSyncStore(directory: directory), clock: { clock.now }, canWrite: { online })
        coordinator.bind(accountID: "account-1")
        return coordinator
    }

    private func engine() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 5, story: .fresh, tradeID: "cafe")
    }

    func testAPlayedWeekIsSentOnceWithTheFiguresOfTheAccount() async throws {
        let clock = Clock()
        let coordinator = makeCoordinator(clock: clock)
        let service = FakeService()
        let e = try engine()
        await coordinator.run(.weekPlayed, engine: e, service: service)
        XCTAssertEqual(service.sent.count, 1)
        XCTAssertEqual(service.sent.first?.gameWeek, e.state.week)
        XCTAssertEqual(service.sent.first?.currency, "NOK")
        XCTAssertNil(coordinator.state.pending)
        await coordinator.run(.weekPlayed, engine: e, service: service)
        XCTAssertEqual(service.sent.count, 1)
    }

    func testOfflineKeepsTheSnapshotAndTheNextRunAfterTheWaitSendsIt() async throws {
        let clock = Clock()
        let coordinator = makeCoordinator(clock: clock)
        let service = FakeService()
        service.replies = [.failure(OnlineError.offline)]
        let e = try engine()
        await coordinator.run(.weekPlayed, engine: e, service: service)
        XCTAssertEqual(service.sent.count, 1)
        XCTAssertNotNil(coordinator.state.pending)
        await coordinator.flush(service: service)
        XCTAssertEqual(service.sent.count, 1)
        clock.now += AccountSyncState.retryBackoff.cap
        await coordinator.flush(service: service)
        XCTAssertEqual(service.sent.count, 2)
        XCTAssertNil(coordinator.state.pending)
    }

    func testNothingIsSentWhileTheLinkCannotWrite() async throws {
        let clock = Clock()
        let coordinator = makeCoordinator(clock: clock, online: false)
        let service = FakeService()
        await coordinator.run(.weekPlayed, engine: try engine(), service: service)
        XCTAssertTrue(service.sent.isEmpty)
        XCTAssertNotNil(coordinator.state.pending)
    }

    func testAStaleAnswerDropsTheSnapshotAndARefusalDoesNotRetry() async throws {
        let clock = Clock()
        let coordinator = makeCoordinator(clock: clock)
        let service = FakeService()
        service.replies = [.success(AccountSyncReceipt(accepted: false, stale: true, holdings: nil))]
        await coordinator.run(.weekPlayed, engine: try engine(), service: service)
        XCTAssertNil(coordinator.state.pending)
        XCTAssertEqual(coordinator.state.refusedStale, 1)
        service.replies = [.failure(OnlineError.rejected("invalid_account"))]
        var later = try engine()
        later.update { s, _, _ in s.week += 1 }
        await coordinator.run(.weekPlayed, engine: later, service: service)
        XCTAssertNil(coordinator.state.pending)
        XCTAssertEqual(coordinator.state.refusedInvalid, 1)
        XCTAssertEqual(service.sent.count, 2)
    }

    func testTheWireWordsMatchTheServerFunction() {
        let snapshot = AccountSnapshot(currency: "NOK", cash: 1, netWorth: 2, gameWeek: 3, holdings: [AccountHolding(kind: "stockLot", id: 4, good: "flour", quantity: 5, value: 6)])
        let account = AccountSyncParams.account(snapshot)
        XCTAssertEqual(account["currency"] as? String, "NOK")
        XCTAssertEqual(account["gameWeek"] as? Double, 3)
        let rows = AccountSyncParams.holdings(snapshot)
        XCTAssertEqual(rows.first?["kind"] as? String, "stockLot")
        XCTAssertEqual(rows.first?["good"] as? String, "flour")
    }

    func testAServerListingBecomesAMarketRowWithDaysLeft() throws {
        let json = #"[{"id":"a1","sellerID":"s1","sellerName":"Paula78","mine":false,"computer":true,"kind":"goods","countryCode":"NO","good":"flour","quantity":40,"unitPrice":9.5,"expiresAt":1100000}]"#
        let rows = try JSONDecoder().decode([ServerListingWire].self, from: Data(json.utf8))
        let listing = try XCTUnwrap(rows.first?.goodsListing(now: Date(timeIntervalSince1970: 1_100_000 - 3 * 86_400 - 10)))
        XCTAssertEqual(listing.daysLeft, 4)
        XCTAssertEqual(listing.sellerName, "Paula78")
        XCTAssertEqual(listing.quantity, 40)
        XCTAssertNil(try JSONDecoder().decode([ServerListingWire].self, from: Data(json.replacingOccurrences(of: "\"goods\"", with: "\"plot\"").utf8)).first?.goodsListing(now: Date()))
    }
}
