import Foundation
import GameCore

public enum MythicWallpapers {
    public static let chanceWeight = 50
    public static let percent: Double = Double(chanceWeight) / 100

    public static var all: [GoldCosmetic] { GoldCosmetics.everything.filter { (c: GoldCosmetic) -> Bool in c.source == .mythic } }

    public static func drops(from kind: BoxKind) -> Bool {
        ThemedBoxes.released && (kind == .elite || kind.themed?.tier == .elite)
    }

    public static func roll(_ kind: BoxKind, owned: Set<String>, seed: String) -> GoldCosmetic? {
        guard drops(from: kind) else { return nil }
        var rng = HashedRandom("mythic|" + seed)
        let hit: Bool = rng.next() * Double(BoxOdds.totalWeight) < Double(chanceWeight)
        let pick: Double = rng.next()
        guard hit else { return nil }
        let pool: [GoldCosmetic] = all.filter { (c: GoldCosmetic) -> Bool in !owned.contains(c.id) }
        guard !pool.isEmpty else { return nil }
        return pool[min(pool.count - 1, Int(pick * Double(pool.count)))]
    }

    public static func disclosure(_ kind: BoxKind) -> (title: String, percent: Double)? {
        drops(from: kind) ? ("Mythic living wallpaper", percent) : nil
    }
}
