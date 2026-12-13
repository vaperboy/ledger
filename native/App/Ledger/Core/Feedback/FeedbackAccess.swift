import Foundation
import Observation

@MainActor @Observable
final class FeedbackAccess {
    static let shared = FeedbackAccess()

    private(set) var canSend = false
    private(set) var canRead = false

    func refresh(using service: any FeedbackService) async {
        let info: FeedbackAccessInfo? = await service.feedbackAccess()
        canSend = info?.send ?? false
        canRead = info?.read ?? false
    }

    func reset() {
        canSend = false
        canRead = false
    }
}
