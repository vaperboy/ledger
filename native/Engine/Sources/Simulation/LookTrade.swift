import Foundation
import GameCore

public enum LookTrade {
    private static let file: JSONValue = ContentFile.load("cosmetics", "gold_cosmetics")
    public static let sources: [String] = LookTrade.file["trade"]["sources"].array.map { (v: JSONValue) -> String in v.string }
    public static let kinds: [String] = LookTrade.file["trade"]["kinds"].array.map { (v: JSONValue) -> String in v.string }
    static let clubPieces: Set<String> = Set(LookTrade.file["club"].array.map { (v: JSONValue) -> String in v["id"].string })
    static let passRewards: Set<String> = Set(SeasonRewards.everything.map { (r: SeasonReward) -> String in r.id })

    public static func trades(_ c: GoldCosmetic) -> Bool {
        sources.contains(c.source.rawValue) && kinds.contains(c.item.kind.rawValue) && !clubPieces.contains(c.id) && !passRewards.contains(c.id)
            && !GoldCosmetics.retired.contains { (r: GoldCosmetic) -> Bool in r.id == c.id }
    }

    public static func trades(_ id: String) -> Bool { GoldCosmetics.cosmetic(id).map { (c: GoldCosmetic) -> Bool in trades(c) } ?? false }

    public static func fee(on price: Int, percent: Double) -> Int {
        min(max(0, price), Int((Double(max(0, price)) * max(0, percent) / 100 - 1e-9).rounded(.up)))
    }

    public static func gone(listed: [String]?, sold: [String]?, owned: [String]) -> Set<String> {
        Set(listed ?? []).union(sold ?? []).subtracting(owned)
    }
}

extension SeasonPass {
    public mutating func part(with ids: Set<String>) {
        guard !ids.isEmpty else { return }
        owned.subtract(ids)
        equipped = equipped.filter { !ids.contains($0.value) }
        otherLooks = otherLooks?.mapValues { (look: [String: String]) -> [String: String] in look.filter { !ids.contains($0.value) } }
    }
}
