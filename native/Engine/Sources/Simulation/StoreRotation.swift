import Foundation
import GameCore

public enum StoreRotation {
    public static let size: Int = 6

    public static func price(_ c: GoldCosmetic) -> Int? { c.price ?? GoldPrices.item(c.id) ?? GoldCosmetics.storePrice(c.rarity) }

    public static func eligible(today: Int = SeasonCatalog.today()) -> [GoldCosmetic] {
        let pass: Set<String> = Set(SeasonRewards.everything.map { (r: SeasonReward) -> String in r.id })
        return GoldCosmetics.visible(today: today).filter { (c: GoldCosmetic) -> Bool in
            (c.source == .box || c.source == .store) && c.item.kind != .saveSlot && c.item.kind != .tradePlate && c.rarity != .legendary
                && !pass.contains(c.id) && (price(c) ?? 0) > 0 && !ThemedBoxes.isExclusive(c.id)
        }
    }

    public static func pick(day: Int, today: Int = SeasonCatalog.today()) -> [GoldCosmetic] {
        let ranked: [(c: GoldCosmetic, k: UInt64)] = eligible(today: today).map { (c: GoldCosmetic) -> (c: GoldCosmetic, k: UInt64) in (c, key(c.id, day)) }
        let sorted: [(c: GoldCosmetic, k: UInt64)] = ranked.sorted { (a: (c: GoldCosmetic, k: UInt64), b: (c: GoldCosmetic, k: UInt64)) -> Bool in
            a.k == b.k ? a.c.id < b.c.id : a.k < b.k
        }
        return sorted.prefix(size).map { (x: (c: GoldCosmetic, k: UInt64)) -> GoldCosmetic in x.c }
    }

    static func key(_ id: String, _ day: Int) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in (String(day) + ":" + id).utf8 {
            h ^= UInt64(b)
            h = h &* 0x0000_0100_0000_01B3
        }
        return h
    }
}
