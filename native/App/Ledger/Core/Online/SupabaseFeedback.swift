import Foundation

extension SupabaseOnlineService {
    func feedbackAccess() async -> FeedbackAccessInfo? {
        guard let data = try? await rpcData("feedback_access", read: true) else { return nil }
        return try? decode(FeedbackAccessInfo.self, data)
    }

    func submitFeedback(_ draft: FeedbackDraft) async throws {
        var path: Any = NSNull()
        if let shot = draft.screenshot, let user = await signedInUserID() {
            let target: String = user.lowercased() + "/" + UUID().uuidString.lowercased() + ".jpg"
            do {
                _ = try await storageData("POST", path: "/feedback/" + target, body: shot, contentType: "image/jpeg")
                path = target
            } catch let error as OnlineError where error == .offline || error == .timedOut {
                throw error
            } catch {
                path = NSNull()
            }
        }
        _ = try await rpcData("submit_feedback", [
            "p_kind": draft.kind.rawValue, "p_body": draft.trimmedText, "p_screenshot": path,
            "p_device": draft.device.device, "p_os": draft.device.os, "p_build": draft.device.build])
    }

    func feedbackList(kind: FeedbackKind?, before: Date?, limit: Int) async throws -> [FeedbackSummary] {
        let k: Any = kind.map { (x: FeedbackKind) -> Any in x.rawValue } ?? NSNull()
        let stamp = ISO8601DateFormatter()
        stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let b: Any = before.map { (d: Date) -> Any in stamp.string(from: d) } ?? NSNull()
        return try decode([FeedbackSummary].self, try await rpcData("admin_feedback_list", ["p_kind": k, "p_before": b, "p_limit": limit], read: true))
    }

    func feedbackDetail(id: String) async throws -> FeedbackDetail {
        try decode(FeedbackDetail.self, try await rpcData("admin_feedback_get", ["p_id": id], read: true))
    }

    func feedbackScreenshot(path: String) async throws -> Data {
        try await storageData("GET", path: "/authenticated/feedback/" + path)
    }

    func rewardTester(player: String, feedback: String?) async throws -> TesterRewardResult {
        let f: Any = feedback.map { (id: String) -> Any in id } ?? NSNull()
        return try decode(TesterRewardResult.self, try await rpcData("admin_reward_tester", ["p_player": player, "p_feedback": f]))
    }

    func testerRewarded(player: String) async throws -> Bool {
        try decode(Bool.self, try await rpcData("admin_tester_rewarded", ["p_player": player], read: true))
    }
}
