import StoreKit
import UIKit

enum RatingRequest {
    @MainActor static func ask() -> Bool {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return false }
        SKStoreReviewController.requestReview(in: scene)
        return true
    }
}
