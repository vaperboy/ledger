import Foundation
import GameCore
import Businesses

public struct ProfileProgress: Codable, Equatable, Sendable {
    public var xp: Int
    public var seen: [String]?
    public var seasonXP: [String: Int]?

    public init(xp: Int = 0, seen: [String]? = nil, seasonXP: [String: Int]? = nil) {
        self.xp = xp
        self.seen = seen
        self.seasonXP = seasonXP
    }

    public func merged(with other: ProfileProgress, today: Int = SeasonCatalog.today()) -> ProfileProgress {
        let both: [String]? = seen == nil && other.seen == nil ? nil : Array(Set((seen ?? []) + (other.seen ?? []))).sorted()
        var seasons: [String: Int] = [:]
        for (k, v) in (seasonXP ?? [:]).merging(other.seasonXP ?? [:], uniquingKeysWith: { (a: Int, b: Int) -> Int in max(a, b) }) {
            guard let n = Int(k), let current = SeasonCatalog.number(onDay: today), n <= current, v > 0 else { continue }
            seasons[k] = v
        }
        return ProfileProgress(xp: max(xp, other.xp), seen: both, seasonXP: seasons.isEmpty ? nil : seasons)
    }

    public func seasonXP(_ number: Int) -> Int { max(0, seasonXP?[String(number)] ?? 0) }
}

public enum PlayerLevel {
    public static let ladderXP = 60
    public static let weekXP = 15
    public static let passPlayXPPerDay = 25
    public static let maxLevel = LevelCurve.maxLevel

    public struct Info: Equatable, Sendable {
        public var level: Int
        public var xp: Int
        public var xpIntoLevel: Int
        public var xpForNext: Int
        public var progress: Double
    }

    public static func threshold(_ level: Int) -> Int { LevelCurve.threshold(level) }

    public static func level(forXP xp: Int) -> Int { LevelCurve.level(forXP: xp) }

    public static func info(_ s: GameState) -> Info {
        let xp: Int = max(0, s.rest["lvl"]?["xp"].int ?? 0)
        let l: Int = level(forXP: xp)
        let into: Int = xp - threshold(l)
        if l >= maxLevel { return Info(level: l, xp: xp, xpIntoLevel: 0, xpForNext: 0, progress: 1) }
        let need: Int = threshold(l + 1) - threshold(l)
        return Info(level: l, xp: xp, xpIntoLevel: into, xpForNext: need, progress: need > 0 ? min(1, Double(into) / Double(need)) : 0)
    }

    @discardableResult
    public static func award(_ s: inout GameState, _ points: Int, today: Int = SeasonCatalog.today(), play: Bool = false) -> Int {
        guard points > 0 else { return 0 }
        let before: Int = info(s).level
        var v = s.rest["lvl"] ?? .object([:])
        v["xp"] = .number(Double(max(0, v["xp"].int) + points))
        let counted: Int = play ? passShare(&v, points, today: today) : points
        if counted > 0, let season = SeasonCatalog.number(onDay: today) {
            var earned: [String: JSONValue] = v["sx"].object
            let key: String = String(season)
            earned[key] = .number(Double(max(0, earned[key]?.int ?? 0) + counted))
            v["sx"] = .object(earned)
        }
        s.rest["lvl"] = v
        let after: Int = info(s).level
        if after > before {
            let rank: PlayerRanks.Rank? = ((before + 1)...after).compactMap { (l: Int) -> PlayerRanks.Rank? in PlayerRanks.reached(atLevel: l) }.last
            Celebrations.add(&s, kind: "milestone", title: "Level \(after)", detail: "You gained a level", reward: "", art: "milestone.rank", tier: 1)
            if let rank {
                let next: String = PlayerRanks.next(afterLevel: after).map { (r: PlayerRanks.Rank) -> String in "Next: \(r.title) at level \(r.level)" } ?? "The top rank"
                Celebrations.add(&s, kind: "milestone", title: "New rank: \(rank.title)", detail: next, reward: "Title: \(rank.title)", art: "milestone.rank", tier: 2)
            }
        }
        return points
    }

    public static func passPlayXPUsed(_ s: GameState, today: Int = SeasonCatalog.today()) -> Int {
        let v: JSONValue = s.rest["lvl"] ?? .null
        return v["pd"].int == today ? min(passPlayXPPerDay, max(0, v["pp"].int)) : 0
    }

    static func passShare(_ v: inout JSONValue, _ points: Int, today: Int) -> Int {
        let used: Int = v["pd"].int == today ? max(0, v["pp"].int) : 0
        let counted: Int = min(points, max(0, passPlayXPPerDay - used))
        v["pd"] = .number(Double(today))
        v["pp"] = .number(Double(used + counted))
        return counted
    }

    static func seasonXPs(_ s: GameState) -> [String: Int]? {
        let earned: [String: JSONValue] = (s.rest["lvl"] ?? .null)["sx"].object
        let out: [String: Int] = earned.mapValues { (v: JSONValue) -> Int in max(0, v.int) }.filter { (e: (key: String, value: Int)) -> Bool in e.value > 0 }
        return out.isEmpty ? nil : out
    }

    public static func seasonXP(_ s: GameState, season: Int) -> Int { max(0, seasonXPs(s)?[String(season)] ?? 0) }

    static func seenIDs(_ s: GameState) -> [String]? {
        guard let v = s.rest["lvl"], !v["seen"].isNull else { return nil }
        return v["seen"].array.map { $0.string }
    }

    public static func profile(of s: GameState) -> ProfileProgress { ProfileProgress(xp: info(s).xp, seen: seenIDs(s), seasonXP: seasonXPs(s)) }

    @discardableResult
    public static func adopt(_ s: inout GameState, profile p: ProfileProgress) -> ProfileProgress {
        let merged: ProfileProgress = profile(of: s).merged(with: p)
        var v = s.rest["lvl"] ?? .object([:])
        v["xp"] = .number(Double(merged.xp))
        s.rest["lvl"] = v
        let seen: [String] = merged.seen ?? LevelGates.reached(level: info(s).level)
        v["seen"] = .array(seen.map { JSONValue.string($0) })
        v["sx"] = .object((merged.seasonXP ?? [:]).mapValues { (n: Int) -> JSONValue in .number(Double(n)) })
        s.rest["lvl"] = v
        return ProfileProgress(xp: merged.xp, seen: seen, seasonXP: merged.seasonXP)
    }

    public static func sweep(_ s: inout GameState) {
        var v = s.rest["lvl"] ?? .object([:])
        let seen: Int? = v["wk"].isNull ? nil : v["wk"].int
        if seen == s.week { return }
        v["wk"] = .number(Double(s.week))
        s.rest["lvl"] = v
        if let seen, s.week > seen { Rewards.grant(&s, source: .week, key: String(s.week), xp: weekXP, play: true) }
    }
}

public extension GameEngine {
    var playerLevel: PlayerLevel.Info { PlayerLevel.info(state) }
    mutating func sweepLevel() { update { s, _, _ in PlayerLevel.sweep(&s) } }
}
