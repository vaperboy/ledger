import Foundation
import GameCore

public struct GoldCosmetic: Equatable, Sendable, Identifiable {
    public enum Source: String, Sendable { case box, store, collection, plan, free, level, rank, mission, event, season, themed, mythic }
    public var item: SeasonReward
    public var rarity: BoxRarity
    public var source: Source
    public var listPrice: Int?
    public var value: String = ""
    public var id: String { item.id }
    public var art: String { item.art }
    public var kindLabel: String { item.kindLabel }

    public var price: Int? {
        guard let p = listPrice else { return nil }
        if let own = GoldPrices.item(id) { return own }
        return source == .store ? (GoldCosmetics.storePrice(rarity) ?? p) : p
    }
}

public enum GoldCosmetics {
    public static func storePrice(_ rarity: BoxRarity) -> Int? {
        GoldPrices.cosmetic(rarity: rarity)
    }

    private static let file: JSONValue = ContentFile.load("cosmetics", "gold_cosmetics")

    static func parse(_ e: JSONValue, source forced: GoldCosmetic.Source? = nil) -> GoldCosmetic {
        let rarity: BoxRarity = ContentFile.rarity(e["rarity"].string)
        let source: GoldCosmetic.Source = forced ?? GoldCosmetic.Source(rawValue: e["source"].string) ?? .store
        let price: Int? = GoldPrices.item(e["id"].string) ?? (source == .store ? GoldCosmetics.storePrice(rarity) : nil)
        let earned: Bool = source != .box && source != .collection && source != .free && source != .event && source != .themed && source != .mythic
        var item: SeasonReward = SeasonReward(id: e["id"].string, tier: 0, premium: false, kind: SeasonReward.Kind(rawValue: e["kind"].string) ?? .badge,
                                              title: e["title"].string, detail: e["detail"].string, colors: ContentFile.colors(e["colors"]),
                                              season: 0, theme: ItemThemes.id(e), founderEdition: e["founderEdition"].bool, accountBound: e["bound"].bool || earned)
        item.art = e["art"].string
        item.style = e["style"].string
        item.animated = e["animated"].bool
        item.animStyle = e["animStyle"].string
        item.anim = e["anim"].string
        if source == .event && rarity == .legendary && !item.animated {
            item.animated = true
            if item.anim.isEmpty { item.anim = item.art + ".anim" }
            if item.animStyle.isEmpty { item.animStyle = "neon" }
        }
        item.rarity = rarity
        item.use = SeasonReward.parseUse(item.kind, e["use"].string)
        return GoldCosmetic(item: item, rarity: rarity, source: source, listPrice: price, value: e["value"].string)
    }

    public static let everything: [GoldCosmetic] = GoldCosmetics.file["cosmetics"].array.map { (e: JSONValue) -> GoldCosmetic in parse(e) } + EventBoxes.cosmetics

    public static let retired: [GoldCosmetic] = GoldCosmetics.file["retired"].array.map { (e: JSONValue) -> GoldCosmetic in parse(e) }

    public static var all: [GoldCosmetic] { visible() }

    public static func visible(today: Int = SeasonCatalog.today()) -> [GoldCosmetic] {
        let hidden: Set<String> = SeasonCatalog.hiddenThemes(today: today)
        let themedShown: Bool = ThemedBoxes.released
        return everything.filter { (c: GoldCosmetic) -> Bool in !hidden.contains(c.item.theme) && (themedShown || (c.source != .themed && c.source != .mythic)) }
    }

    public static func cosmetic(_ id: String) -> GoldCosmetic? { everything.first { $0.id == id } ?? retired.first { $0.id == id } }

    public static func boxPool(_ rarity: BoxRarity, owned: Set<String>, today: Int = SeasonCatalog.today()) -> [GoldCosmetic] {
        visible(today: today).filter { (c: GoldCosmetic) -> Bool in
            c.rarity == rarity && c.item.kind != .saveSlot && (c.source == .box || c.source == .store) && !owned.contains(c.id) && !ThemedBoxes.isExclusive(c.id)
        }
    }

    public static var storeItems: [GoldCosmetic] { visible().filter { $0.price != nil && !ThemedBoxes.isExclusive($0.id) } }
}

extension SeasonRewards {
    public static func item(_ id: String) -> SeasonReward? {
        everything.first { $0.id == id } ?? GoldCosmetics.cosmetic(id)?.item
    }
}
