import Foundation

enum TrackingStatus: Equatable, Sendable {
    case notDetermined, restricted, denied, authorized
}

enum TrackingPolicy {
    static func shouldAsk(status: TrackingStatus, appActive: Bool, consentStepDone: Bool) -> Bool {
        status == .notDetermined && appActive && consentStepDone
    }
}
