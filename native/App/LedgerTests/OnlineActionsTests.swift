import XCTest
import GameCore
import OnlineLogic
@testable import Ledger

private final class ScriptedWrites: OnlineWriteService, @unchecked Sendable {
    enum Step { case ok(Bool), fail(OnlineError) }

    private let lock = NSLock()
    private var steps: [Step]
    private var statusDone: Bool
    private(set) var keys: [String] = []
    private(set) var statusCalls = 0

    init(_ steps: [Step], statusDone: Bool = false) {
        self.steps = steps
        self.statusDone = statusDone
    }

    var calls: Int { lock.lock(); defer { lock.unlock() }; return keys.count }

    func runOnce(key: String, op: String, args: [String: JSONScalar], device: String) async throws -> RunOnceResult {
        lock.lock()
        keys.append(key)
        let step: Step = steps.isEmpty ? .ok(false) : steps.removeFirst()
        lock.unlock()
        switch step {
        case .ok(let replayed): return RunOnceResult(replayed: replayed, raw: .object(["replayed": .bool(replayed)]))
        case .fail(let e): throw e
        }
    }

    func requestStatus(key: String) async throws -> RequestStatus {
        lock.lock(); statusCalls += 1; lock.unlock()
        return RequestStatus(done: statusDone, result: nil)
    }

    func claimDevice(_ device: String, takeover: Bool) async throws -> DeviceClaim {
        DeviceClaim(holder: device, epoch: 1, idleSeconds: 0, now: nil)
    }

    func reserveSettlements(device: String) async throws -> [OnlineSettlementRow] { [] }

    func saveGame(slot: Int, payload: String, expect: Int?, force: Bool, device: String) async throws -> SaveReceipt { SaveReceipt(rev: 1) }
    func saveRevision(slot: Int) async throws -> Int { 0 }
}

@MainActor
final class OnlineActionsTests: XCTestCase {
    private var directory: URL!
    private var toasts: [MBEvent] = []
    private var feedback = 0

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("queue-" + UUID().uuidString, isDirectory: true)
        toasts = []
        feedback = 0
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func make(_ service: ScriptedWrites, link: OnlineLink? = nil) -> OnlineActions {
        let actions = OnlineActions(service: service, link: link ?? OnlineLink(monitoring: false), queueStore: WriteQueueStore(directory: directory), sleep: { _ in }, clock: { 1_000 }, autoDrain: false)
        actions.refuseFeedback = { [unowned self] in self.feedback += 1 }
        actions.device = { "phone" }
        actions.bind(accountID: "acct") { [unowned self] (e: MBEvent) in self.toasts.append(e) }
        return actions
    }

    private func spec(scope: String = "auction:1", live: Bool = true, ttl: Double? = nil, op: String = "place_bid") -> WriteSpec {
        WriteSpec(op: op, args: ["amount": .number(1_515)], label: "Bid 1,515 on Brass abacus", scope: scope, overlay: .figure(delta: 15), needsLiveLink: live, timeToLive: ttl, expect: nil)
    }

    func testOfflineMoneyWriteIsRefusedWithoutCallingTheServer() async {
        let service = ScriptedWrites([])
        let link = OnlineLink(monitoring: false)
        link.observe(.path(satisfied: false, constrained: false))
        let actions = make(service, link: link)
        let result = await actions.perform(spec())
        XCTAssertEqual(result, .rolledBack(ConflictVoice.transport(.offline)))
        XCTAssertEqual(service.calls, 0)
        XCTAssertFalse(actions.isPending(scope: "auction:1"))
        XCTAssertTrue(actions.queue.items.isEmpty)
    }

    func testRetryAfterTimeoutSendsTheSameKeyTwice() async {
        let service = ScriptedWrites([.fail(.offline), .ok(false)])
        let actions = make(service)
        let result = await actions.perform(spec())
        guard case .done = result else { return XCTFail("expected done") }
        XCTAssertEqual(service.keys.count, 2)
        XCTAssertEqual(Set(service.keys).count, 1)
        XCTAssertFalse(actions.isPending(scope: "auction:1"))
    }

    func testReplayedAnswerPostsNoToast() async {
        let actions = make(ScriptedWrites([.ok(true)]))
        _ = await actions.perform(spec())
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertEqual(feedback, 0)
    }

    func testRefusalWithRollBackCallsUndoOnceAndPostsOneToast() async {
        let actions = make(ScriptedWrites([.fail(.rejected("auction_cash"))]))
        var applied = 0
        var undone = 0
        let result = await actions.perform(spec(), apply: { applied += 1 }, undo: { undone += 1 })
        guard case .rolledBack(let voice) = result else { return XCTFail("expected rollback") }
        XCTAssertEqual(voice.text, "Not enough cash, counting what is held in your bids.")
        XCTAssertEqual(applied, 1)
        XCTAssertEqual(undone, 1)
        XCTAssertEqual(toasts.count, 1)
        XCTAssertEqual(feedback, 1)
        XCTAssertFalse(actions.isPending(scope: "auction:1"))
    }

    func testQueueableWriteSurvivesSaveAndLoad() async {
        let service = ScriptedWrites(Array(repeating: .fail(.offline), count: 5))
        let actions = make(service)
        let result = await actions.perform(spec(scope: "friend:7", live: false, ttl: 3_600, op: "send_friend_request"))
        guard case .pending(let key) = result else { return XCTFail("expected pending") }
        let reloaded = WriteQueueStore(directory: directory).load(accountID: "acct")
        XCTAssertEqual(reloaded.items.map(\.id), [key])
        XCTAssertEqual(reloaded.items.first?.label, "Bid 1,515 on Brass abacus")
    }

    func testLiveOnlyWriteIsNotInTheSavedFile() async {
        let service = ScriptedWrites(Array(repeating: .fail(.offline), count: 5))
        let actions = make(service)
        let result = await actions.perform(spec())
        guard case .pending = result else { return XCTFail("expected pending") }
        XCTAssertTrue(actions.queue.items.isEmpty)
        XCTAssertTrue(WriteQueueStore(directory: directory).load(accountID: "acct").items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: WriteQueueStore(directory: directory).fileURL(accountID: "acct").path))
    }

    func testUnknownOutcomeConfirmsWhenStatusIsDone() async {
        let service = ScriptedWrites(Array(repeating: .fail(.offline), count: 5), statusDone: true)
        let actions = make(service)
        let result = await actions.perform(spec())
        guard case .pending(let key) = result else { return XCTFail("expected pending") }
        XCTAssertTrue(actions.isPending(scope: "auction:1"))
        await actions.waitForWatcher(key: key)
        XCTAssertFalse(actions.isPending(scope: "auction:1"))
        XCTAssertGreaterThan(service.statusCalls, 0)
        XCTAssertTrue(toasts.isEmpty)
    }

    func testUnknownOutcomeRollsBackAfterTheBudget() async {
        let service = ScriptedWrites(Array(repeating: .fail(.offline), count: 5), statusDone: false)
        let actions = make(service)
        guard case .pending(let key) = await actions.perform(spec()) else { return XCTFail("expected pending") }
        await actions.waitForWatcher(key: key)
        XCTAssertFalse(actions.isPending(scope: "auction:1"))
        XCTAssertEqual(toasts.map(\.text), [ConflictVoice.transport(.unknownOutcome).text])
    }

    func testQueueSettlesInOrderAndDropsStaleAccountFiles() async {
        let store = WriteQueueStore(directory: directory)
        var q = WriteQueue()
        _ = q.enqueue(WriteIntent(id: "r-1", op: "send_friend_request", args: [:], label: "Friend request to Mira", scope: "friend:1", createdAt: 0, expiresAt: 5_000))
        store.save(q, accountID: "other")
        let actions = make(ScriptedWrites([]))
        XCTAssertTrue(actions.queue.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.fileURL(accountID: "other").path))
    }

    func testFriendThreadKeyIgnoresOrder() {
        XCTAssertEqual(ChatThreadKey.friend("b7", "a3"), ChatThreadKey.friend("a3", "b7"))
        XCTAssertEqual(ChatThreadKey.friend("b7", "a3").key, "friend:a3:b7")
        XCTAssertEqual(ChatThreadKey.deal("9").key, "deal:9")
        XCTAssertEqual(ChatThreadKey.venture("4").key, "venture:4")
    }
}
