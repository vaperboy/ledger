import Foundation
import GameCore

public struct ThemedBox: Equatable, Sendable, Identifiable {
    public var id: String
    public var themeID: String
    public var themeTitle: String
    public var tier: EventTier
    public var art: String
    public var colors: [UInt32]
    public var items: [String]
    public var kind: BoxKind? { BoxKind(rawValue: id) }
    public var fullTitle: String { themeTitle + " " + tier.title + " box" }
}

public enum ThemedBoxes {
    private static let file: JSONValue = ContentFile.load("boxes", "themed")

    public static var released: Bool {
        if let v = ServerPriceBook.shared.value("themed", "released") { return v != 0 }
        return file["released"].bool
    }

    public static let all: [ThemedBox] = file["themes"].array.flatMap { (t: JSONValue) -> [ThemedBox] in
        EventTier.allCases.map { (tier: EventTier) -> ThemedBox in
            ThemedBox(id: t["id"].string + tier.title, themeID: t["id"].string, themeTitle: t["title"].string, tier: tier, art: t["art"].string,
                      colors: ContentFile.colors(t["colors"]), items: t["tiers"][tier.rawValue].array.map { (i: JSONValue) -> String in i.string })
        }
    }

    public static let byID: [String: ThemedBox] = Dictionary(uniqueKeysWithValues: all.map { (b: ThemedBox) -> (String, ThemedBox) in (b.id, b) })

    public static let themeIDs: [String] = all.reduce(into: [String]()) { (out: inout [String], b: ThemedBox) in
        if !out.contains(b.themeID) { out.append(b.themeID) }
    }

    public static let itemTheme: [String: String] = all.reduce(into: [String: String]()) { (out: inout [String: String], b: ThemedBox) in
        for id in b.items { out[id] = b.themeID }
    }

    public static func boxes(theme: String) -> [ThemedBox] { all.filter { $0.themeID == theme } }

    public static func isExclusive(_ itemID: String) -> Bool { released && itemTheme[itemID] != nil }

    public static func pool(_ kind: BoxKind, _ rarity: BoxRarity, owned: Set<String>) -> [GoldCosmetic] {
        guard let box = kind.themed else { return [] }
        return box.items.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }.filter { (c: GoldCosmetic) -> Bool in
            c.rarity == rarity && !owned.contains(c.id)
        }
    }

    public static func firstTier(of itemID: String) -> EventTier? {
        all.filter { $0.items.contains(itemID) }.map(\.tier).min { (a: EventTier, b: EventTier) -> Bool in
            EventTier.allCases.firstIndex(of: a) ?? 0 < EventTier.allCases.firstIndex(of: b) ?? 0
        }
    }
}
