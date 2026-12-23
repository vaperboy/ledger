import Foundation
import GameCore

public enum LevelRewards {
    public struct Reward: Equatable, Sendable, Identifiable {
        public var level: Int
        public var gold: Int
        public var outfit: String?
        public var id: Int { level }
    }

    public static let all: [Reward] = ContentFile.load("progression", "level_rewards")["rewards"].array.map { (e: JSONValue) -> Reward in
        Reward(level: e["level"].int, gold: e["gold"].int, outfit: e["outfit"].isNull ? nil : e["outfit"].string)
    }.sorted { (a: Reward, b: Reward) -> Bool in a.level < b.level }

    public static func reward(at level: Int) -> Reward? { all.first { (r: Reward) -> Bool in r.level == level } }

    public static func due(from: Int, to: Int) -> [Reward] { all.filter { (r: Reward) -> Bool in r.level > from && r.level <= to } }

    public static var outfitIDs: Set<String> { Set(all.compactMap { (r: Reward) -> String? in r.outfit }) }

    public static func isLevelOutfit(_ id: String) -> Bool { outfitIDs.contains(id) }

    public static func outfits(upTo level: Int) -> [String] {
        all.filter { $0.level <= level }.compactMap { $0.outfit } + skins(upTo: level)
    }

    public static func skins(upTo level: Int) -> [String] {
        GoldCosmetics.everything.filter { (c: GoldCosmetic) -> Bool in
            c.source == .level && (c.item.kind == .bankCard || c.item.kind == .screenBackground) && (Int(c.value) ?? Int.max) <= level
        }.map { (c: GoldCosmetic) -> String in c.id }
    }

    public static func skins(at level: Int) -> [GoldCosmetic] {
        let before: Set<String> = Set(skins(upTo: level - 1))
        return skins(upTo: level).filter { (id: String) -> Bool in !before.contains(id) }.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
    }

    public static func cards(at level: Int) -> [CardDef] {
        CardCatalog.levelRewards.filter { $0.level == level }.compactMap { CardCatalog.def($0.defID) }
    }

    public static func skinName(_ c: GoldCosmetic) -> String { c.item.title + " " + c.kindLabel.lowercased() }
}
