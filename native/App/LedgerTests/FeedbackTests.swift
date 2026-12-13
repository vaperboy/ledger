import XCTest
import UIKit
@testable import Ledger

final class FakeFeedbackService: FeedbackService, @unchecked Sendable {
    private let lock = NSLock()
    private var kinds: [FeedbackKind?] = []
    private var befores: [Date?] = []
    private var sent: [FeedbackDraft] = []
    private var rewards: [(player: String, feedback: String?)] = []
    var access: FeedbackAccessInfo?
    var pages: [[FeedbackSummary]] = []
    var submitError: Error?
    var rewardError: Error?
    var rewardedAlready = false

    var askedKinds: [FeedbackKind?] { lock.withLock { kinds } }
    var askedBefores: [Date?] { lock.withLock { befores } }
    var submitted: [FeedbackDraft] { lock.withLock { sent } }
    var rewarded: [(player: String, feedback: String?)] { lock.withLock { rewards } }

    func feedbackAccess() async -> FeedbackAccessInfo? { access }

    func submitFeedback(_ draft: FeedbackDraft) async throws {
        if let submitError { throw submitError }
        lock.withLock { sent.append(draft) }
    }

    func feedbackList(kind: FeedbackKind?, before: Date?, limit: Int) async throws -> [FeedbackSummary] {
        lock.withLock {
            kinds.append(kind)
            befores.append(before)
            return pages.isEmpty ? [] : pages.removeFirst()
        }
    }

    func rewardTester(player: String, feedback: String?) async throws -> TesterRewardResult {
        if let rewardError { throw rewardError }
        lock.withLock { rewards.append((player, feedback)) }
        return TesterRewardResult(gold: 500, item: "gold.flair.tester")
    }

    func testerRewarded(player: String) async throws -> Bool { rewardedAlready }
}

enum FeedbackFixtures {
    static let device = FeedbackDevice(device: "iPhone17,1", os: "27.0", build: "1.0 (52)")

    static func summary(_ id: String, _ kind: FeedbackKind = .bug, ageHours: Double = 1, player: String = "p1") -> FeedbackSummary {
        FeedbackSummary(id: id, kind: kind, preview: "Text " + id, hasScreenshot: false, at: Date(timeIntervalSince1970: 1_800_000_000 - ageHours * 3600), build: "1.0 (52)",
                        player: FeedbackPlayer(id: player, code: "AB-" + player, name: "Player " + player), rewarded: false)
    }

    static func service(_ handler: @escaping FakeTransport.Handler) -> (SupabaseOnlineService, FakeTransport) {
        let transport = FakeTransport(handler)
        let tokens = AuthFixtures.provider(store: MemorySessionStore(AuthFixtures.session()), transport: transport)
        return (SupabaseOnlineService(baseURL: AuthFixtures.base, apiKey: "key", tokens: tokens, transport: transport), transport)
    }

    static func body(_ request: URLRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
    }
}

final class FeedbackWireTests: XCTestCase {
    func testAnOldServerWithoutTheCallHidesFeedback() async {
        let (service, _) = FeedbackFixtures.service { _ in (Data(#"{"code":"PGRST202","message":"Could not find the function public.feedback_access without parameters in the schema cache"}"#.utf8), 404) }
        let none: FeedbackAccessInfo? = await service.feedbackAccess()
        XCTAssertNil(none)
        let access = await MainActor.run { FeedbackAccess() }
        await access.refresh(using: service)
        let shown = await MainActor.run { (access.canSend, access.canRead) }
        XCTAssertFalse(shown.0)
        XCTAssertFalse(shown.1)
    }

    func testANewServerShowsFeedbackToPlayersAndTheAdminPartsOnlyToAdministrators() async {
        for admin in [false, true] {
            let (service, _) = FeedbackFixtures.service { _ in (Data(#"{"send":true,"read":\#(admin)}"#.utf8), 200) }
            let access = await MainActor.run { FeedbackAccess() }
            await access.refresh(using: service)
            let shown = await MainActor.run { (access.canSend, access.canRead) }
            XCTAssertTrue(shown.0)
            XCTAssertEqual(shown.1, admin)
        }
    }

    func testAnOfflinePlayerDoesNotSeeTheButtonAndItComesBackWhenTheServerAnswers() async {
        let (service, _) = FeedbackFixtures.service { _ in throw URLError(.notConnectedToInternet) }
        let access = await MainActor.run { FeedbackAccess() }
        await access.refresh(using: service)
        let hidden = await MainActor.run { access.canSend }
        XCTAssertFalse(hidden)
        let back = FakeFeedbackService()
        back.access = FeedbackAccessInfo(send: true, read: false)
        await access.refresh(using: back)
        let shown = await MainActor.run { access.canSend }
        XCTAssertTrue(shown)
    }

    func testTheScreenshotGoesToStorageFirstAndItsPathRidesWithTheFeedback() async throws {
        let shot = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let (service, transport) = FeedbackFixtures.service { request in
            request.url?.path.hasPrefix("/storage/v1/object/feedback/") == true ? (Data(#"{"Key":"feedback/x"}"#.utf8), 200) : (Data(#"{"ok":true,"id":"f1"}"#.utf8), 200)
        }
        let draft = FeedbackDraft(kind: .idea, text: "  Let me rename a company.  ", screenshot: shot, device: FeedbackFixtures.device)
        try await service.submitFeedback(draft)
        let upload = try XCTUnwrap(transport.requests.first { $0.url?.path.hasPrefix("/storage/v1/object/feedback/") == true })
        XCTAssertEqual(upload.httpMethod, "POST")
        XCTAssertEqual(upload.value(forHTTPHeaderField: "Content-Type"), "image/jpeg")
        XCTAssertEqual(upload.httpBody, shot)
        let folder: String = try XCTUnwrap(upload.url?.path.replacingOccurrences(of: "/storage/v1/object/feedback/", with: ""))
        XCTAssertTrue(folder.hasPrefix("u1/") && folder.hasSuffix(".jpg"))
        let call = try XCTUnwrap(transport.requests.first { $0.url?.path == "/rest/v1/rpc/submit_feedback" })
        let body = FeedbackFixtures.body(call)
        XCTAssertEqual(body["p_kind"] as? String, "idea")
        XCTAssertEqual(body["p_body"] as? String, "Let me rename a company.")
        XCTAssertEqual(body["p_screenshot"] as? String, folder)
        XCTAssertEqual(body["p_device"] as? String, "iPhone17,1")
        XCTAssertEqual(body["p_os"] as? String, "27.0")
        XCTAssertEqual(body["p_build"] as? String, "1.0 (52)")
    }

    func testFeedbackWithoutAScreenshotUploadsNothing() async throws {
        let (service, transport) = FeedbackFixtures.service { _ in (Data(#"{"ok":true,"id":"f1"}"#.utf8), 200) }
        try await service.submitFeedback(FeedbackDraft(kind: .bug, text: "It froze", screenshot: nil, device: FeedbackFixtures.device))
        XCTAssertFalse(transport.paths.contains { $0.hasPrefix("/storage/") })
        XCTAssertTrue(FeedbackFixtures.body(try XCTUnwrap(transport.requests.last))["p_screenshot"] is NSNull)
    }

    func testAScreenshotThatCannotBeStoredDoesNotStopTheText() async throws {
        let (service, transport) = FeedbackFixtures.service { request in
            request.url?.path.hasPrefix("/storage/") == true ? (Data(#"{"message":"Payload too large"}"#.utf8), 413) : (Data(#"{"ok":true,"id":"f1"}"#.utf8), 200)
        }
        try await service.submitFeedback(FeedbackDraft(kind: .bug, text: "It froze", screenshot: Data([1, 2, 3]), device: FeedbackFixtures.device))
        XCTAssertTrue(FeedbackFixtures.body(try XCTUnwrap(transport.requests.last))["p_screenshot"] is NSNull)
    }

    func testTheAdminListAsksForTheTypeAndThePageEdge() async throws {
        let row = #"[{"id":"f1","kind":"bug","preview":"x","hasScreenshot":true,"at":"2026-12-13T10:00:00.123456+00:00","build":"1.0 (52)","player":{"id":"p1","code":"AB-CD","name":"Pia"},"rewarded":false}]"#
        let (service, transport) = FeedbackFixtures.service { _ in (Data(row.utf8), 200) }
        let rows = try await service.feedbackList(kind: .bug, before: Date(timeIntervalSince1970: 1_800_000_000), limit: 30)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.player.name, "Pia")
        XCTAssertEqual(rows.first?.hasScreenshot, true)
        let body = FeedbackFixtures.body(try XCTUnwrap(transport.requests.last))
        XCTAssertEqual(body["p_kind"] as? String, "bug")
        XCTAssertEqual(body["p_limit"] as? Int, 30)
        XCTAssertNotNil(body["p_before"] as? String)
    }

    func testTheServerAnswersMapToPlainMessages() {
        func message(_ key: String) -> String? {
            let error: OnlineError = SupabaseWire.mapError(status: 400, body: Data(#"{"message":"\#(key)"}"#.utf8))
            if case .rejected(let text) = error { return text }
            return nil
        }
        XCTAssertEqual(message("already_rewarded"), "This player already got the tester reward.")
        XCTAssertEqual(message("invalid_feedback_text"), "Write at least a few words, up to 2000 characters.")
        XCTAssertNotNil(message("unknown_feedback"))
        XCTAssertNotNil(message("invalid_screenshot"))
    }

    func testAGrantNoticeCarriesTheThankYouLineAndOldNoticesStillDecode() throws {
        let withNote = try JSONDecoder().decode([ServerGrantNotice].self, from: Data(#"[{"gold":500,"item":"gold.flair.tester","box":null,"boxes":0,"note":"Thanks for helping build Ledger!"}]"#.utf8))
        XCTAssertEqual(withNote.first?.note, "Thanks for helping build Ledger!")
        XCTAssertEqual(withNote.first?.item, "gold.flair.tester")
        let old = try JSONDecoder().decode([ServerGrantNotice].self, from: Data(#"[{"gold":10,"item":null,"box":null,"boxes":0}]"#.utf8))
        XCTAssertNil(old.first?.note)
    }
}

final class FeedbackFormTests: XCTestCase {
    func testTheTextNeedsAFewWordsAndStopsAtTheLimit() {
        func ready(_ text: String) -> Bool { FeedbackDraft(kind: .bug, text: text, screenshot: nil, device: FeedbackFixtures.device).isReady }
        XCTAssertFalse(ready(""))
        XCTAssertFalse(ready("  ab  "))
        XCTAssertTrue(ready("  abc  "))
        XCTAssertTrue(ready(String(repeating: "x", count: 2000)))
        XCTAssertFalse(ready(String(repeating: "x", count: 2001)))
    }

    func testDeviceLinesFitTheServerLimits() {
        let device = FeedbackDevice.make(machine: "iPhone17,1", systemVersion: "27.0", shortVersion: "1.0", buildNumber: "52")
        XCTAssertEqual(device, FeedbackDevice(device: "iPhone17,1", os: "27.0", build: "1.0 (52)"))
        let long = FeedbackDevice.make(machine: String(repeating: "m", count: 90), systemVersion: String(repeating: "9", count: 50), shortVersion: String(repeating: "v", count: 40), buildNumber: "7")
        XCTAssertEqual(long.device.count, 60)
        XCTAssertEqual(long.os.count, 30)
        XCTAssertEqual(long.build.count, 30)
        XCTAssertEqual(FeedbackDevice.make(machine: "x", systemVersion: "1", shortVersion: "2.0", buildNumber: "").build, "2.0")
    }

    func testScreenshotsAreScaledToTheLongestEdgeOf1280() {
        XCTAssertEqual(FeedbackScreenshot.targetSize(for: CGSize(width: 1206, height: 2622)), CGSize(width: 589, height: 1280))
        XCTAssertEqual(FeedbackScreenshot.targetSize(for: CGSize(width: 2622, height: 1206)), CGSize(width: 1280, height: 589))
        XCTAssertEqual(FeedbackScreenshot.targetSize(for: CGSize(width: 800, height: 1200)), CGSize(width: 800, height: 1200))
        XCTAssertEqual(FeedbackScreenshot.targetSize(for: CGSize(width: 1280, height: 600)), CGSize(width: 1280, height: 600))
    }

    func testABigScreenshotIsDownscaledAndStaysUnderTheServerLimit() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 3200), format: format).image { ctx in
            UIColor.darkGray.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 2400, height: 3200))
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 200, y: 300, width: 1500, height: 900))
        }
        let data: Data = try XCTUnwrap(FeedbackScreenshot.encode(big))
        let small: UIImage = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(max(small.size.width * small.scale, small.size.height * small.scale), 1280, accuracy: 1)
        XCTAssertLessThanOrEqual(data.count, FeedbackScreenshot.byteLimit)
        XCTAssertEqual(data.prefix(2), Data([0xFF, 0xD8]))
    }

    @MainActor func testTheFormSendsOnceAndKeepsTheTextWhenItFails() async {
        let service = FakeFeedbackService()
        let model = FeedbackModel(service: service, device: FeedbackFixtures.device, screenshot: Data([1, 2]))
        XCTAssertFalse(model.canSend)
        model.kind = .idea
        model.text = "  Add a night mode  "
        XCTAssertTrue(model.canSend)
        service.submitError = OnlineError.offline
        let failed = await model.send()
        XCTAssertFalse(failed)
        XCTAssertEqual(model.text, "  Add a night mode  ")
        XCTAssertNotNil(model.failure)
        XCTAssertTrue(model.canSend)
        service.submitError = nil
        let sentNow = await model.send()
        XCTAssertTrue(sentNow)
        XCTAssertNil(model.failure)
        let again = await model.send()
        XCTAssertFalse(again)
        XCTAssertEqual(service.submitted.count, 1)
        XCTAssertEqual(service.submitted.first?.kind, .idea)
        XCTAssertEqual(service.submitted.first?.trimmedText, "Add a night mode")
        XCTAssertEqual(service.submitted.first?.screenshot, Data([1, 2]))
    }

    @MainActor func testThePlayerCanRemoveTheScreenshotBeforeSending() async {
        let service = FakeFeedbackService()
        let model = FeedbackModel(service: service, device: FeedbackFixtures.device, screenshot: Data([1, 2]))
        model.text = "The market list jumps"
        model.removeScreenshot()
        XCTAssertNil(model.screenshot)
        _ = await model.send()
        XCTAssertNil(service.submitted.first?.screenshot)
    }
}

@MainActor
final class AdminFeedbackModelTests: XCTestCase {
    func testTheListLoadsNewestFirstAsTheServerSendsItAndFiltersByType() async {
        let service = FakeFeedbackService()
        service.pages = [[FeedbackFixtures.summary("a", .bug, ageHours: 1), FeedbackFixtures.summary("b", .idea, ageHours: 2)], [FeedbackFixtures.summary("c", .idea, ageHours: 2)]]
        let model = AdminFeedbackModel(service: service)
        await model.load()
        XCTAssertEqual(model.items.map(\.id), ["a", "b"])
        XCTAssertTrue(model.noOlder)
        await model.select(.idea)
        XCTAssertEqual(model.filter, .idea)
        XCTAssertEqual(service.askedKinds.count, 2)
        XCTAssertEqual(service.askedKinds.last ?? nil, FeedbackKind.idea)
        XCTAssertEqual(model.items.map(\.id), ["c"])
    }

    func testOlderPagesStartAfterTheLastRowAndSkipRepeats() async {
        let service = FakeFeedbackService()
        let first: [FeedbackSummary] = (0..<AdminFeedbackModel.pageSize).map { (i: Int) -> FeedbackSummary in FeedbackFixtures.summary("r\(i)", .bug, ageHours: Double(i + 1)) }
        service.pages = [first, [first[AdminFeedbackModel.pageSize - 1], FeedbackFixtures.summary("older", .other, ageHours: 99)]]
        let model = AdminFeedbackModel(service: service)
        await model.load()
        XCTAssertFalse(model.noOlder)
        await model.loadOlder()
        XCTAssertEqual(service.askedBefores.last ?? nil, first.last?.at)
        XCTAssertEqual(model.items.count, AdminFeedbackModel.pageSize + 1)
        XCTAssertEqual(model.items.last?.id, "older")
        XCTAssertTrue(model.noOlder)
    }

    func testRewardingMarksEveryItemFromThatPlayer() async {
        let service = FakeFeedbackService()
        service.pages = [[FeedbackFixtures.summary("a", player: "p1"), FeedbackFixtures.summary("b", player: "p2"), FeedbackFixtures.summary("c", player: "p1")]]
        let model = AdminFeedbackModel(service: service)
        await model.load()
        let reward = TesterRewardModel(service: service, playerID: "p1", playerName: "Pia", feedbackID: "a", onRewarded: { (id: String) -> Void in model.markRewarded(player: id) })
        let done = await reward.reward()
        XCTAssertTrue(done)
        XCTAssertEqual(model.items.map(\.rewarded), [true, false, true])
        XCTAssertEqual(service.rewarded.first?.player, "p1")
        XCTAssertEqual(service.rewarded.first?.feedback, "a")
    }

    func testTheSecondRewardIsRefusedWithAPlainMessageAndNothingIsSent() async {
        let service = FakeFeedbackService()
        let reward = TesterRewardModel(service: service, playerID: "p1", playerName: "Pia")
        let first = await reward.reward()
        XCTAssertTrue(first)
        XCTAssertEqual(reward.rewarded, true)
        XCTAssertNotNil(reward.done)
        let second = await reward.reward()
        XCTAssertFalse(second)
        XCTAssertEqual(service.rewarded.count, 1)
    }

    func testAServerRefusalForADoubleRewardShowsItsMessageAndMarksThePlayerRewarded() async {
        let service = FakeFeedbackService()
        service.rewardError = OnlineError.rejected("This player already got the tester reward.")
        let reward = TesterRewardModel(service: service, playerID: "p1", playerName: "Pia")
        let done = await reward.reward()
        XCTAssertFalse(done)
        XCTAssertEqual(reward.failure, "This player already got the tester reward.")
        XCTAssertEqual(reward.rewarded, true)
    }

    func testAPlayerAlreadyRewardedOnTheServerIsKnownBeforeTheButton() async {
        let service = FakeFeedbackService()
        service.rewardedAlready = true
        let reward = TesterRewardModel(service: service, playerID: "p1", playerName: "Pia")
        XCTAssertNil(reward.rewarded)
        await reward.check()
        XCTAssertEqual(reward.rewarded, true)
        let done = await reward.reward()
        XCTAssertFalse(done)
        XCTAssertTrue(service.rewarded.isEmpty)
    }
}

final class TeamNoteQueueTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "feedback-notes-" + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testNotesWaitUntilAGameIsOpenAndAreKeptInOrder() {
        let d = defaults()
        XCTAssertTrue(TeamNoteQueue.pending(d).isEmpty)
        TeamNoteQueue.add("Thanks for helping build Ledger!", d)
        TeamNoteQueue.add("Second", d)
        XCTAssertEqual(TeamNoteQueue.pending(d), ["Thanks for helping build Ledger!", "Second"])
        TeamNoteQueue.clear(d)
        XCTAssertTrue(TeamNoteQueue.pending(d).isEmpty)
    }

    func testTheQueueKeepsOnlyTheNewestTwenty() {
        let d = defaults()
        for i in 0..<25 { TeamNoteQueue.add("n\(i)", d) }
        XCTAssertEqual(TeamNoteQueue.pending(d).count, 20)
        XCTAssertEqual(TeamNoteQueue.pending(d).first, "n5")
    }
}

final class MockFeedbackBookTests: XCTestCase {
    func testTheStandInRefusesASecondRewardForTheSamePlayer() async throws {
        let book = MockFeedbackBook()
        let first = try await book.reward("p1")
        XCTAssertEqual(first.gold, 500)
        do {
            _ = try await book.reward("p1")
            XCTFail("the second reward went through")
        } catch OnlineError.rejected(let text) {
            XCTAssertTrue(text.contains("already"))
        }
        let again = await book.isRewarded("p1")
        XCTAssertTrue(again)
    }
}
