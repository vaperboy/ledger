import Foundation
import Observation

enum LinkQuality: Equatable {
    case online, slow, offline, reconnecting
}

@MainActor @Observable
final class OnlineLink {
    static let shared = OnlineLink()

    var quality: LinkQuality = .online
    var lastOK: Date?
}
