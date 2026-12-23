import Foundation
import Businesses
import Simulation
import GameCore

enum LeaderboardScope: String, CaseIterable, Sendable {
    case global, city, country, friends

    var title: String {
        switch self {
        case .global: return "World"
        case .city: return "Nearby"
        case .country: return "Country"
        case .friends: return "Friends"
        }
    }
}

protocol LeaderboardService: Sendable {
    func publish(_ mine: LeaderboardSubmission) async
    func submissions(scope: LeaderboardScope) async -> [LeaderboardSubmission]
    func friends() async -> [LeaderboardSubmission]?
    func changes(scope: LeaderboardScope) async -> BoardChanges
}

extension LeaderboardService {
    func friends() async -> [LeaderboardSubmission]? { nil }
    func changes(scope: LeaderboardScope) async -> BoardChanges { BoardChanges() }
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
