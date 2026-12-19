import Foundation
import Businesses
import Simulation

enum LeaderboardScope: String, CaseIterable, Sendable {
    case global, city, country

    var title: String {
        switch self {
        case .global: return "World"
        case .city: return "City"
        case .country: return "Country"
        }
    }
}

protocol LeaderboardService: Sendable {
    func publish(_ mine: LeaderboardSubmission) async
    func submissions(scope: LeaderboardScope) async -> [LeaderboardSubmission]
}

struct OfflineLeaderboardService: LeaderboardService {
    func publish(_ mine: LeaderboardSubmission) async {}
    func submissions(scope: LeaderboardScope) async -> [LeaderboardSubmission] { [] }
}

enum LeaderboardBackend {
    static func make() -> any LeaderboardService { online() }
}
