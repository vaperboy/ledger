import Foundation
import Observation

struct LaunchStatus: Decodable, Equatable, Sendable {
    var updateRequired: Bool
    var maintenance: Bool
    var message: String
    var storeUrl: String
    var minBuild: Int

    static let open = LaunchStatus(updateRequired: false, maintenance: false, message: "", storeUrl: "", minBuild: 0)
}

struct LaunchConfig: Decodable, Equatable, Sendable {
    var minBuild: Int
    var maintenance: Bool
    var message: String
    var storeUrl: String
}

enum LaunchBlocker: Equatable {
    case updateRequired(storeURL: URL)
    case maintenance(message: String)
}

@MainActor @Observable
final class LaunchGuard {
    static let shared = LaunchGuard()
    static let fallbackStore = URL(string: "https://apps.apple.com")!

    private(set) var blocker: LaunchBlocker?

    static var build: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }

    func check(service: any OnlineService) async {
        if let forced = TestHooks.shared.launchForce {
            apply(forced == "update" ? LaunchStatus(updateRequired: true, maintenance: false, message: "", storeUrl: "", minBuild: 999_999)
                                     : LaunchStatus(updateRequired: false, maintenance: true, message: "We are improving the market.", storeUrl: "", minBuild: 0))
            return
        }
        guard let status = try? await service.launchStatus(build: Self.build) else { return }
        apply(status)
    }

    private func apply(_ status: LaunchStatus) {
        if status.updateRequired {
            blocker = .updateRequired(storeURL: URL(string: status.storeUrl).flatMap { (u: URL) -> URL? in u.scheme == "https" ? u : nil } ?? Self.fallbackStore)
        } else if status.maintenance {
            blocker = .maintenance(message: status.message)
        } else {
            blocker = nil
        }
    }
}
