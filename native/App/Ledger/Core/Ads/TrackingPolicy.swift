import Foundation

enum TrackingStatus: Equatable, Sendable {
    case notDetermined, restricted, denied, authorized
}

enum TrackingPolicy {
    static let promptAllowed = false

    static func shouldAsk(status: TrackingStatus, appActive: Bool, consentStepDone: Bool) -> Bool {
        promptAllowed && status == .notDetermined && appActive && consentStepDone
    }
}
