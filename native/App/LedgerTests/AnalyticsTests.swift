import XCTest
@testable import Ledger

private actor SentBatches {
    private(set) var batches: [[AnalyticsEvent]] = []
    private var failure: OnlineError?

    func fail(with error: OnlineError?) { failure = error }

    func take(_ batch: [AnalyticsEvent]) throws {
        if let failure { throw failure }
        batches.append(batch)
    }
}

@MainActor
final class AnalyticsTests: XCTestCase {
    private var now: Double = 1_000_000
    private var file: URL!
    private var defaults: UserDefaults!
    private var suite: String = ""

    override func setUp() async throws {
        suite = "analytics-tests-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
        file = FileManager.default.temporaryDirectory.appendingPathComponent(suite + ".json")
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: file)
    }

    private func client(collecting: Bool = true, sent: SentBatches) -> Analytics {
        let analytics = Analytics(collecting: collecting, file: file, defaults: defaults, build: 7, clock: { [unowned self] () -> Double in self.now })
        if collecting { analytics.start(sender: { (batch: [AnalyticsEvent]) in try await sent.take(batch) }) }
        return analytics
    }

    func testAllowedNamesMatchTheServerList() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        var server: Set<String> = []
        for file in ["0177_analytics.sql", "0271_feature_usage.sql"] {
            let migration = try String(contentsOf: root.appendingPathComponent("supabase/migrations/" + file), encoding: .utf8)
            let start = try XCTUnwrap(migration.range(of: "insert into private.analytics_names (name) values"))
            let end = try XCTUnwrap(migration.range(of: ";", range: start.upperBound..<migration.endIndex))
            let listed = migration[start.upperBound..<end.lowerBound].components(separatedBy: " on conflict")[0]
            let parts = listed.split(separator: "'", omittingEmptySubsequences: false)
            server.formUnion(parts.enumerated().filter { $0.offset % 2 == 1 }.map { String($0.element) })
        }
        XCTAssertEqual(server, Set(AnalyticsName.allCases.map(\.rawValue)))
    }

    func testSwitchingSharingOffDropsAndStopsEvents() {
        let analytics = client(sent: SentBatches())
        analytics.track(.storeView)
        analytics.sharing = false
        XCTAssertTrue(analytics.queue.events.isEmpty)
        analytics.track(.storeView)
        XCTAssertTrue(analytics.queue.events.isEmpty)
        analytics.sharing = true
        analytics.track(.storeView)
        XCTAssertEqual(analytics.queue.events.count, 1)
    }

    func testQueueSendsInBatchesAndKeepsTheNewest() async {
        var queue = AnalyticsQueue()
        for i in 0..<(AnalyticsQueue.capacity + 10) {
            queue.add(AnalyticsEvent(name: .storeView, session: UUID(), at: Double(i), build: 1, props: [:]))
        }
        XCTAssertEqual(queue.events.count, AnalyticsQueue.capacity)
        XCTAssertEqual(queue.events.first?.at, 10)
        XCTAssertEqual(queue.batch.count, AnalyticsQueue.batchSize)
        queue.remove(queue.batch)
        XCTAssertEqual(queue.events.count, AnalyticsQueue.capacity - AnalyticsQueue.batchSize)
        queue.prune(now: AnalyticsQueue.maxAge + 100)
        XCTAssertEqual(queue.events.first?.at, 100)
    }

    func testFlushSendsAndSurvivesARestartWhileOffline() async {
        let sent = SentBatches()
        await sent.fail(with: .offline)
        let first = client(sent: sent)
        for _ in 0..<3 { first.track(.storeView, ["screen": .text("store")]) }
        await first.flush()
        first.waitForWrites()
        XCTAssertEqual(first.queue.events.count, 3)

        await sent.fail(with: nil)
        let second = client(sent: sent)
        XCTAssertEqual(second.queue.events.count, 3)
        await second.flush()
        second.waitForWrites()
        let batches = await sent.batches
        XCTAssertEqual(batches.map(\.count), [3])
        XCTAssertTrue(second.queue.events.isEmpty)
    }

    func testARefusedBatchIsDroppedAfterSeveralTries() async {
        let sent = SentBatches()
        await sent.fail(with: .rejected("no"))
        let analytics = client(sent: sent)
        analytics.track(.bankruptcy)
        for _ in 0..<5 { await analytics.flush() }
        XCTAssertTrue(analytics.queue.events.isEmpty)
    }

    func testNothingIsKeptWhenNotCollecting() async {
        let analytics = client(collecting: false, sent: SentBatches())
        analytics.sessionBegan()
        analytics.track(.storeView)
        analytics.funnel(.funnelStart)
        analytics.serverFailed(call: "save_game", kind: "offline")
        XCTAssertTrue(analytics.queue.events.isEmpty)
        XCTAssertFalse(Analytics.collects(arguments: ["Ledger", "-showcase"], underTest: false, debugBuild: false))
        XCTAssertFalse(Analytics.collects(arguments: ["Ledger", "-ui-net", "slow"], underTest: false, debugBuild: false))
        XCTAssertFalse(Analytics.collects(arguments: ["Ledger"], underTest: true, debugBuild: false))
        XCTAssertFalse(Analytics.collects(arguments: ["Ledger"], underTest: false, debugBuild: true))
        XCTAssertTrue(Analytics.collects(arguments: ["Ledger"], underTest: false, debugBuild: false))
    }

    func testSessionsFunnelAndRepeatedErrors() {
        let analytics = client(sent: SentBatches())
        analytics.sessionBegan()
        analytics.funnel(.funnelStart)
        analytics.funnel(.funnelStart)
        now += 90
        analytics.sessionEnded()
        now += 10
        analytics.sessionBegan()
        now += 30
        analytics.sessionEnded()
        analytics.serverFailed(call: "save_game", kind: "offline")
        analytics.serverFailed(call: "save_game", kind: "offline")
        let events = analytics.queue.events
        XCTAssertEqual(events.map(\.name), [.sessionStart, .funnelStart, .sessionEnd, .sessionEnd, .serverError])
        XCTAssertEqual(events[3].props["seconds"], .int(120))
        XCTAssertEqual(events[3].props["last_step"], .text("funnel_start"))
        XCTAssertEqual(events[4].props["count"], .int(2))
        XCTAssertEqual(Set(events.map(\.session)).count, 1)
    }

    func testCallNamesCarryNoIdentifiers() {
        XCTAssertEqual(Analytics.callName(path: "/rest/v1/rpc/save_game"), "save_game")
        XCTAssertEqual(Analytics.callName(path: "/rest/v1/save_blobs"), "save_blobs")
        XCTAssertEqual(Analytics.callName(path: "/functions/v1/attest"), "attest")
        XCTAssertEqual(Analytics.callName(path: "/storage/v1/object/shots/0b1c/a.jpg"), "storage")
        XCTAssertEqual(Analytics.failureKind(OnlineError.rejected("private words")), "rejected")
        XCTAssertNil(Analytics.failureKind(OnlineError.notSignedIn))
    }
}
