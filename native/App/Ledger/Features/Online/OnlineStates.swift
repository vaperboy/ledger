import OnlineLogic
import SwiftUI

enum OnlineWords {
    static let loadFailed = "Could not load this. Check your connection and try again."
    static let listMayBeOld = "This list may be old. Check your connection."

    static func friendly(_ error: Error) -> String {
        if let e = error as? OnlineError {
            switch e {
            case .offline: return ConflictVoice.transport(.offline).text
            case .timedOut: return ConflictVoice.transport(.timedOut).text
            case .busy: return ConflictVoice.transport(.busy).text
            default: if let text = e.errorDescription { return text }
            }
        }
        if error is URLError { return ConflictVoice.transport(.offline).text }
        return "That did not go through. Please try again."
    }
}
