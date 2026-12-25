import Foundation
import GameCore
import Simulation

enum RankAvatar: Equatable {
    case directory(PlayerProfile)
    case name(String, isYou: Bool)
}

struct RankRowLine: Equatable, Identifiable {
    var id: String
    var rank: Int
    var name: String
    var value: Double
    var valueText: String
    var isYou: Bool
    var avatar: RankAvatar
    var showsFigure: Bool
    var moved: Int? = nil
}

struct RankBoardSummary: Equatable {
    var heroRank: Int?
    var count: Int
    var top: [RankRowLine]
    var around: [RankRowLine]
    var you: RankRowLine?
    var next: RankNext?
    var best: [RankRowLine] = []
}

struct RankNext: Equatable {
    var rank: Int
    var name: String
    var gapText: String?
    var fraction: Double?

    static func make(you: RankRowLine?, rows: [RankRowLine], format: (Double) -> String) -> RankNext? {
        guard let you, you.rank > 1 else { return nil }
        let ahead: [RankRowLine] = rows.filter { (l: RankRowLine) -> Bool in !l.isYou && l.rank < you.rank }
        guard let next: RankRowLine = ahead.max(by: { (a: RankRowLine, b: RankRowLine) -> Bool in a.rank < b.rank }) else { return nil }
        guard next.showsFigure else { return RankNext(rank: next.rank, name: next.name, gapText: nil, fraction: nil) }
        let gap: Double = max(0, next.value - you.value)
        let fraction: Double? = next.value > 0 && you.value >= 0 ? min(1, you.value / next.value) : nil
        return RankNext(rank: next.rank, name: next.name, gapText: gap > 0 ? format(gap) : nil, fraction: fraction)
    }

    var line: String {
        if let gapText { return gapText + " to pass " + name }
        return fraction == nil ? name + " is next ahead of you" : "Level with " + name
    }
}

enum RankLooks {
    static func missing(rows: [RankRowLine], known: [String: PlayerProfile]) -> [String] {
        var seen: Set<String> = []
        return rows.filter { (l: RankRowLine) -> Bool in !l.isYou && !isComputer(l.id) }.map { (l: RankRowLine) -> String in l.id }
            .filter { (id: String) -> Bool in known[id] == nil && seen.insert(id).inserted }
    }

    static func isComputer(_ id: String) -> Bool { id.hasPrefix("cp-") }
}

struct RankOpened: Identifiable, Hashable {
    var id: String
    var name: String
}
