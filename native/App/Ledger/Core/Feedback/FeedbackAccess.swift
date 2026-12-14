import Foundation
import Observation

@MainActor @Observable
final class FeedbackAccess {
    static let shared = FeedbackAccess()

    private(set) var canSend = false
    private(set) var canRead = false
    private(set) var loaded = false

    func refresh(using service: any FeedbackService) async {
        let info: FeedbackAccessInfo? = await service.feedbackAccess()
        canSend = info?.send ?? false
        canRead = info?.read ?? false
        loaded = info != nil
    }

    func refreshIfNeeded(using service: any FeedbackService) async {
        guard !loaded else { return }
        await refresh(using: service)
    }

    func reset() {
        canSend = false
        canRead = false
        loaded = false
    }
}
