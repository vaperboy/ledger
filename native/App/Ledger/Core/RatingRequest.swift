import StoreKit
import UIKit

/// Shows the system rating dialog; kept apart so StoreKit's `Message` type never clashes with the game's.
enum RatingRequest {
    /// Returns false when no active window is available to show it in.
    @MainActor static func ask() -> Bool {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return false }
        SKStoreReviewController.requestReview(in: scene)
        return true
    }
}
