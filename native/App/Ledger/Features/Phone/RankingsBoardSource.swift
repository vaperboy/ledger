import Foundation
import Businesses
import Simulation

protocol LeaderboardService: Sendable {
    func publish(_ mine: LeaderboardSubmission) async
    func submissions() async -> [LeaderboardSubmission]
}

struct OfflineLeaderboardService: LeaderboardService {
    func publish(_ mine: LeaderboardSubmission) async {}
    func submissions() async -> [LeaderboardSubmission] { [] }
}

enum LeaderboardBackend {
    static func make() -> any LeaderboardService { online() }
}
