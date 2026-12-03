import StoreKit
import UIKit

enum RatingRequest {
    @MainActor static func ask() -> Bool {
        guard !TestHooks.shared.noPrompts else { return false }
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return false }
        SKStoreReviewController.requestReview(in: scene)
        return true
    }
}
