import Foundation
import Observation

@MainActor @Observable
final class AdminFeedbackModel {
    static let pageSize = 30

    private(set) var items: [FeedbackSummary] = []
    private(set) var filter: FeedbackKind?
    private(set) var loading = false
    private(set) var loaded = false
    private(set) var noOlder = false
    var failure: String?

    @ObservationIgnored private let service: any FeedbackService

    init(service: any FeedbackService) { self.service = service }

    func load() async {
        loading = true
        defer { loading = false }
        do {
            let page: [FeedbackSummary] = try await service.feedbackList(kind: filter, before: nil, limit: Self.pageSize)
            items = page
            noOlder = page.count < Self.pageSize
            failure = nil
            loaded = true
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }

    func select(_ kind: FeedbackKind?) async {
        guard kind != filter else { return }
        filter = kind
        await load()
    }

    func loadOlder() async {
        guard let last = items.last, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let page: [FeedbackSummary] = try await service.feedbackList(kind: filter, before: last.at, limit: Self.pageSize)
            let known: Set<String> = Set(items.map { (f: FeedbackSummary) -> String in f.id })
            items.append(contentsOf: page.filter { (f: FeedbackSummary) -> Bool in !known.contains(f.id) })
            noOlder = page.count < Self.pageSize
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }

    func markRewarded(player: String) {
        items = items.map { (f: FeedbackSummary) -> FeedbackSummary in
            var copy: FeedbackSummary = f
            if f.player.id == player { copy.rewarded = true }
            return copy
        }
    }

    func detail(_ id: String) async throws -> FeedbackDetail { try await service.feedbackDetail(id: id) }

    func screenshot(_ path: String) async -> Data? { try? await service.feedbackScreenshot(path: path) }
}

@MainActor @Observable
final class TesterRewardModel {
    let playerID: String
    let playerName: String
    let feedbackID: String?
    private(set) var rewarded: Bool?
    private(set) var busy = false
    private(set) var done: String?
    private(set) var failure: String?

    @ObservationIgnored private let service: any FeedbackService
    @ObservationIgnored private let onRewarded: (String) -> Void

    init(service: any FeedbackService, playerID: String, playerName: String, feedbackID: String? = nil, known: Bool? = nil, onRewarded: @escaping (String) -> Void = { _ in }) {
        self.service = service
        self.playerID = playerID
        self.playerName = playerName
        self.feedbackID = feedbackID
        self.rewarded = known
        self.onRewarded = onRewarded
    }

    func check() async {
        if rewarded == true { return }
        rewarded = (try? await service.testerRewarded(player: playerID)) ?? false
    }

    @discardableResult
    func reward() async -> Bool {
        guard !busy, rewarded != true else { return false }
        busy = true
        failure = nil
        defer { busy = false }
        do {
            let result: TesterRewardResult = try await service.rewardTester(player: playerID, feedback: feedbackID)
            rewarded = true
            done = playerName + " got the Tester badge and \(result.gold) gold, with a thank-you message."
            onRewarded(playerID)
            return true
        } catch {
            failure = OnlineWords.friendly(error)
            if case OnlineError.rejected(let text) = error, text.contains("already") { rewarded = true }
            return false
        }
    }
}
