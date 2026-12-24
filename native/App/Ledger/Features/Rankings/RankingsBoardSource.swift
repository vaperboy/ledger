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

enum RankView: String, CaseIterable, Hashable, Sendable {
    case nearby = "Nearby", world = "World", friends = "Friends"
}

enum RankWeek {
    static func moved(_ kind: LeaderboardKind, scope: LeaderboardScope, week: Int, rank: Int, defaults: UserDefaults = .standard) -> Int? {
        let key: String = "rankings.week." + kind.rawValue + "." + scope.rawValue
        if defaults.object(forKey: key) as? Int != week {
            defaults.set(defaults.integer(forKey: key + ".last"), forKey: key + ".base")
            defaults.set(week, forKey: key)
        }
        defaults.set(rank, forKey: key + ".last")
        let base: Int = defaults.integer(forKey: key + ".base")
        return base > 0 ? base - rank : nil
    }

    static func words(_ moved: Int?, count: Int) -> String {
        let total: String = count == 1 ? "of 1 player" : "of \(count) players"
        guard let moved else { return total }
        if moved == 0 { return "Same place as last week" }
        let places: String = abs(moved) == 1 ? "1 place" : "\(abs(moved)) places"
        return (moved > 0 ? "Up " : "Down ") + places + " this week"
    }

    static func playerMoved(server: Int?, stored: Int?) -> Int? { server ?? stored }

    static func friendRows(all: [LeaderboardSubmission], ids: Set<String>, server: [LeaderboardSubmission]?) -> [LeaderboardSubmission] {
        server ?? all.filter { (s: LeaderboardSubmission) -> Bool in ids.contains(s.playerID) }
    }

    static func unlisted(friends: [PlayerProfile], rows: [LeaderboardSubmission]) -> [PlayerProfile] {
        let listed: Set<String> = Set(rows.map(\.playerID))
        return friends.filter { (p: PlayerProfile) -> Bool in !listed.contains(p.id) }
    }

    static func nearby(_ lines: [LeaderboardEntry], reach: Int = 3) -> [LeaderboardEntry] {
        guard let at = lines.firstIndex(where: { (l: LeaderboardEntry) -> Bool in l.isYou }) else { return Array(lines.prefix(reach * 2 + 1)) }
        let low: Int = max(0, min(at - reach, lines.count - reach * 2 - 1))
        return Array(lines[low..<min(lines.count, low + reach * 2 + 1)])
    }
}
