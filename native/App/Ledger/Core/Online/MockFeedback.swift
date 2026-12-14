import Foundation
import UIKit

actor MockFeedbackBook {
    private var items: [FeedbackDetail] = MockFeedbackBook.seed()
    private var shots: [String: Data] = [:]
    private var rewarded: Set<String> = []

    static let shared = MockFeedbackBook()

    private static func player(_ n: Int) -> FeedbackPlayer {
        let names: [String] = ["Mara Voss", "Ines Duarte", "Kofi Mensah", "Ada Moreau"]
        return FeedbackPlayer(id: "mock-player-\(n)", code: "MK\(n)-TEST", name: names[n % names.count])
    }

    private static func seed() -> [FeedbackDetail] {
        guard ProcessInfo.processInfo.arguments.contains("-showcase") else { return [] }
        let now: Date = Date()
        func item(_ n: Int, _ kind: FeedbackKind, _ body: String, shot: Bool, hours: Double, device: String, os: String) -> FeedbackDetail {
            FeedbackDetail(id: "mock-feedback-\(n)", kind: kind, body: body, screenshot: shot ? "mock/\(n).jpg" : nil, device: device, os: os,
                           build: "1.0 (52)", at: now.addingTimeInterval(-hours * 3600), player: player(n), rewarded: false)
        }
        return [
            item(1, .bug, "The bank screen freezes for a second when I repay a loan. It happened three times today, always right after the day report.", shot: true, hours: 1.5, device: "iPhone17,1", os: "27.0"),
            item(2, .idea, "Let me rename a company after founding it. I picked a name in a hurry and now I am stuck with it.", shot: false, hours: 5, device: "iPhone16,2", os: "26.2"),
            item(3, .other, "Love the art. Is a Mac version planned?", shot: false, hours: 20, device: "iPhone15,4", os: "26.1"),
            item(4, .bug, "Market prices show kroner twice in the sell sheet.", shot: true, hours: 30, device: "iPhone17,3", os: "27.0"),
        ]
    }

    private static func picture() -> Data {
        let size = CGSize(width: 390, height: 844)
        let image: UIImage = UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(MB.cardFill).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(MB.brass).setFill()
            ctx.fill(CGRect(x: 24, y: 80, width: 200, height: 28))
            UIColor(MB.cardHair).setFill()
            for row in 0..<5 { ctx.fill(CGRect(x: 24, y: 140 + CGFloat(row) * 96, width: 342, height: 80)) }
        }
        return image.jpegData(compressionQuality: 0.7) ?? Data()
    }

    func submit(_ draft: FeedbackDraft, as me: FeedbackPlayer) {
        let id: String = "mock-sent-\(items.count + 1)"
        if let shot = draft.screenshot { shots[id] = shot }
        items.insert(FeedbackDetail(id: id, kind: draft.kind, body: draft.trimmedText, screenshot: draft.screenshot == nil ? nil : "mock/\(id).jpg", device: draft.device.device,
                                    os: draft.device.os, build: draft.device.build, at: Date(), player: me, rewarded: false), at: 0)
    }

    func list(kind: FeedbackKind?, before: Date?, limit: Int) -> [FeedbackSummary] {
        let rows: [FeedbackSummary] = items.filter { (f: FeedbackDetail) -> Bool in
            (kind == nil || f.kind == kind) && (before.map { (d: Date) -> Bool in f.at < d } ?? true)
        }.sorted { (a: FeedbackDetail, b: FeedbackDetail) -> Bool in a.at > b.at }.prefix(limit).map { (f: FeedbackDetail) -> FeedbackSummary in
            FeedbackSummary(id: f.id, kind: f.kind, preview: String(f.body.prefix(140)), hasScreenshot: f.screenshot != nil, at: f.at, build: f.build,
                            player: f.player, rewarded: rewarded.contains(f.player.id))
        }
        return rows
    }

    func detail(_ id: String) throws -> FeedbackDetail {
        guard var f = items.first(where: { (x: FeedbackDetail) -> Bool in x.id == id }) else { throw OnlineError.notFound }
        f.rewarded = rewarded.contains(f.player.id)
        return f
    }

    func screenshot(_ path: String) throws -> Data {
        if let id = items.first(where: { (x: FeedbackDetail) -> Bool in x.screenshot == path })?.id, let data = shots[id] { return data }
        guard items.contains(where: { (x: FeedbackDetail) -> Bool in x.screenshot == path }) else { throw OnlineError.notFound }
        return Self.picture()
    }

    func reward(_ player: String) throws -> TesterRewardResult {
        guard !rewarded.contains(player) else { throw OnlineError.rejected("This player already got the tester reward.") }
        rewarded.insert(player)
        return TesterRewardResult(gold: 500, item: "gold.flair.tester")
    }

    func isRewarded(_ player: String) -> Bool { rewarded.contains(player) }
}

extension MockOnlineService {
    func feedbackAccess() async -> FeedbackAccessInfo? {
        let preview: Bool = ProcessInfo.processInfo.arguments.contains("-showcase")
        return preview ? FeedbackAccessInfo(send: true, read: true) : nil
    }

    func submitFeedback(_ draft: FeedbackDraft) async throws {
        await MockFeedbackBook.shared.submit(draft, as: FeedbackPlayer(id: "mock-me", code: "ME-TEST", name: "You"))
    }

    func feedbackList(kind: FeedbackKind?, before: Date?, limit: Int) async throws -> [FeedbackSummary] {
        await MockFeedbackBook.shared.list(kind: kind, before: before, limit: limit)
    }

    func feedbackDetail(id: String) async throws -> FeedbackDetail { try await MockFeedbackBook.shared.detail(id) }

    func feedbackScreenshot(path: String) async throws -> Data { try await MockFeedbackBook.shared.screenshot(path) }

    func rewardTester(player: String, feedback: String?) async throws -> TesterRewardResult { try await MockFeedbackBook.shared.reward(player) }

    func testerRewarded(player: String) async throws -> Bool { await MockFeedbackBook.shared.isRewarded(player) }
}
