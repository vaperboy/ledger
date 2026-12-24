import Foundation
import Businesses
import Simulation
import GameCore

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

enum BoardRankMemory {
    static func rankKey(_ kind: LeaderboardKind) -> String { "rankings.lastRank." + kind.rawValue }

    static func lastRank(_ kind: LeaderboardKind) -> Int? {
        let stored: Int = UserDefaults.standard.integer(forKey: rankKey(kind))
        return stored > 0 ? stored : nil
    }
}
