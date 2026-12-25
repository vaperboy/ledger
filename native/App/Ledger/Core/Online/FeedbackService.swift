import Foundation

enum FeedbackKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case bug, idea, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bug: return "Bug"
        case .idea: return "Idea"
        case .other: return "Other"
        }
    }
    var prompt: String {
        switch self {
        case .bug: return "What went wrong, and what were you doing?"
        case .idea: return "What would make Magnate better?"
        case .other: return "What is on your mind?"
        }
    }
}

struct FeedbackDevice: Equatable, Sendable {
    var device: String
    var os: String
    var build: String
}

struct FeedbackDraft: Sendable {
    static let textRange: ClosedRange<Int> = 3...2000
    static let textLimit = 2000

    var kind: FeedbackKind
    var text: String
    var screenshot: Data?
    var device: FeedbackDevice
    var place: String = ""

    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var sentText: String { FeedbackPlace.body(place: place, text: trimmedText) }
    var isReady: Bool { Self.textRange.contains(trimmedText.count) }
}

struct FeedbackAccessInfo: Decodable, Equatable, Sendable {
    var send: Bool
    var read: Bool
}

struct FeedbackPlayer: Decodable, Equatable, Hashable, Sendable {
    var id: String
    var code: String
    var name: String
}

struct FeedbackSummary: Decodable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var kind: FeedbackKind
    var preview: String
    var hasScreenshot: Bool
    var at: Date
    var build: String
    var player: FeedbackPlayer
    var rewarded: Bool
}

struct FeedbackDetail: Decodable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var kind: FeedbackKind
    var body: String
    var screenshot: String?
    var device: String
    var os: String
    var build: String
    var at: Date
    var player: FeedbackPlayer
    var rewarded: Bool
}

struct TesterRewardResult: Decodable, Equatable, Sendable {
    var gold: Int
    var item: String
}

protocol FeedbackService: Sendable {
    func feedbackAccess() async -> FeedbackAccessInfo?
    func submitFeedback(_ draft: FeedbackDraft) async throws
    func feedbackList(kind: FeedbackKind?, before: Date?, limit: Int) async throws -> [FeedbackSummary]
    func feedbackDetail(id: String) async throws -> FeedbackDetail
    func feedbackScreenshot(path: String) async throws -> Data
    func rewardTester(player: String, feedback: String?) async throws -> TesterRewardResult
    func testerRewarded(player: String) async throws -> Bool
}

extension FeedbackService {
    func feedbackAccess() async -> FeedbackAccessInfo? { nil }
    func submitFeedback(_ draft: FeedbackDraft) async throws { throw OnlineError.rejected("Feedback needs the server.") }
    func feedbackList(kind: FeedbackKind?, before: Date?, limit: Int) async throws -> [FeedbackSummary] { [] }
    func feedbackDetail(id: String) async throws -> FeedbackDetail { throw OnlineError.notFound }
    func feedbackScreenshot(path: String) async throws -> Data { throw OnlineError.notFound }
    func rewardTester(player: String, feedback: String?) async throws -> TesterRewardResult { throw OnlineError.notAdmin }
    func testerRewarded(player: String) async throws -> Bool { false }
}
