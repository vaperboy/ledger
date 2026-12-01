import Foundation
import Observation

enum LinkQuality: Equatable, Sendable { case online, slow, offline, reconnecting }

@MainActor @Observable
final class OnlineLink {
    static let shared = OnlineLink()

    private(set) var quality: LinkQuality = .online

    static func force(_ q: LinkQuality) {
        guard TestHooks.shared.urlsAllowed else { return }
        shared.quality = q
    }
}
