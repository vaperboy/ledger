import StoreKit
import UIKit

enum RatingRequest {
    private static let sessionsKey: String = "ledger.sessionsStarted"

    static func beginSession() {
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: sessionsKey) + 1, forKey: sessionsKey)
    }

    @MainActor static var allowed: Bool {
        !TestHooks.shared.urlsAllowed && UserDefaults.standard.integer(forKey: sessionsKey) >= 2
    }

    @MainActor static func ask() -> Bool {
        guard !TestHooks.shared.noPrompts else { return false }
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return false }
        SKStoreReviewController.requestReview(in: scene)
        return true
    }
}
