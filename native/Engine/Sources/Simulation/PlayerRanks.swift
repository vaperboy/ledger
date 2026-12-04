import Foundation
import GameCore
import SaveSystem

public enum PlayerRanks {
    public struct Rank: Equatable, Sendable, Identifiable {
        public var index: Int
        public var title: String
        public var level: Int
        public var id: Int { index }
    }

    public static let all: [Rank] = [
        ("Street Vendor", 1), ("Shopkeeper", 4), ("Trader", 8), ("Merchant", 12), ("Entrepreneur", 17), ("Executive", 23), ("Magnate", 30),
        ("Mogul", 40), ("Tycoon", 50), ("Baron", 60), ("Industrialist", 70), ("Titan", 80), ("Dynasty Founder", 90), ("Legend", 100)
    ].enumerated().map { (e: (offset: Int, element: (String, Int))) -> Rank in Rank(index: e.offset, title: e.element.0, level: e.element.1) }

    public static let hallOfFameIndex: Int = 7

    public static func rank(level: Int) -> Rank { all.last { (r: Rank) -> Bool in r.level <= level } ?? all[0] }

    public static func reached(atLevel level: Int) -> Rank? { all.first { (r: Rank) -> Bool in r.level == level && r.index > 0 } }

    public static func next(afterLevel level: Int) -> Rank? { all.first { (r: Rank) -> Bool in r.level > level } }

    public static func goalOutfits(_ s: GameState) -> [String] {
        (s.rest[ProgressionMigration.goalOutfitsKey] ?? .null).array.map { (v: JSONValue) -> String in v.string }
    }
}

public extension GameEngine {
    var playerRank: PlayerRanks.Rank { PlayerRanks.rank(level: playerLevel.level) }
    var inHallOfFame: Bool { playerRank.index >= PlayerRanks.hallOfFameIndex }
    var goalOutfits: [String] { PlayerRanks.goalOutfits(state) }
}
