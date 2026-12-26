import SwiftUI
import GameCore
import Simulation

enum WardrobeSource: Sendable, Equatable { case store, pass, boxes, other }

enum WardrobeArt: Equatable, Sendable {
    case outfit(String)
    case head(AvatarLook)
    case backdrop(SeasonReward)
    case card(CardDef)
    case flair(SeasonReward)
    case swatch(Int)
    case skin(MBSkinItem)
}

struct WardrobeItem: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var owned: Bool
    var worn: Bool
    var how: String
    var source: WardrobeSource
    var rarity: MBRarity?
    var art: WardrobeArt
    var price: Int? = nil
    var theme: String = ""
}

enum WardrobeTab: String, CaseIterable {
    case outfit = "Outfit", hair = "Hair", face = "Face", extras = "Extras", backdrop = "Backdrop", name = "Name", flair = "Emblem"
}

@MainActor
private enum WardrobeHow {
    struct Entry: Sendable {
        var how: String
        var source: WardrobeSource
    }

    static let table: [String: Entry] = build()

    private static func build() -> [String: Entry] {
        var out: [String: Entry] = [:]
        for g in GoldCosmetics.all { out[g.id] = entry(g) }
        for s in SeasonRewards.all { out[s.id] = Entry(how: passText(s), source: .pass) }
        return out
    }

    static func passText(_ s: SeasonReward) -> String { "Season Pass step \(s.tier)" + (s.premium ? ", premium track" : "") }

    private static func entry(_ g: GoldCosmetic) -> Entry {
        switch g.source {
        case .store: return Entry(how: g.listPrice.map { (p: Int) -> String in "Store, " + StoreText.gold(p) } ?? "Store", source: .store)
        case .box: return Entry(how: "Cosmetic boxes", source: .boxes)
        case .collection: return Entry(how: "Complete a collection", source: .other)
        case .plan: return Entry(how: "Magnate plans", source: .other)
        case .gift: return Entry(how: "Given by the Magnate team", source: .other)
        case .free: return Entry(how: "Free", source: .other)
        case .level: return Entry(how: "Reach level " + g.value, source: .other)
        case .rank: return Entry(how: "Reach the rank " + (Int(g.value).flatMap { (i: Int) -> String? in i < PlayerRanks.all.count ? PlayerRanks.all[i].title : nil } ?? g.value), source: .other)
        case .mission: return Entry(how: "Sometimes found with a mission reward", source: .other)
        case .season: return Entry(how: "Season Pass reward", source: .pass)
        case .event: return Entry(how: EventBoxes.home(of: g.id).map { (s: EventSet) -> String in "Event box: " + s.title } ?? "Event boxes", source: .boxes)
        }
    }

    static func card(_ d: CardDef) -> Entry {
        if let l = CardCatalog.levelRewards.first(where: { (x: CardCatalog.LevelReward) -> Bool in x.defID == d.id }) { return Entry(how: "Reach level \(l.level)", source: .other) }
        if let s = SeasonRewards.all.first(where: { (x: SeasonReward) -> Bool in x.id == d.id }) { return Entry(how: passText(s), source: .pass) }
        return Entry(how: "Card packs", source: .boxes)
    }
}

struct WardrobeSummary: ScreenSummary {
    var outfits: [WardrobeItem]
    var hairStyles: [WardrobeItem]
    var hairColours: [WardrobeItem]
    var faces: [WardrobeItem]
    var skins: [WardrobeItem]
    var backdrops: [WardrobeItem]
    var cards: [WardrobeItem]
    var flairs: [WardrobeItem]
    var extras: [WardrobeItem] = []

    func items(_ tab: WardrobeTab) -> [WardrobeItem] {
        switch tab {
        case .outfit: return outfits
        case .hair: return hairStyles
        case .face: return faces
        case .extras: return extras
        case .backdrop: return backdrops + cards
        case .flair: return flairs
        case .name: return []
        }
    }

    func swatches(_ tab: WardrobeTab) -> [WardrobeItem] {
        switch tab {
        case .hair: return hairColours
        case .face: return skins
        default: return []
        }
    }

    @MainActor
    static func how(_ r: SeasonReward) -> String { WardrobeHow.table[r.id]?.how ?? "Not available yet" }

    @MainActor
    static func make(local: ProfileLocal, season: SeasonModel, avatars: AvatarModel, cabinet: Cabinet, look: AvatarLook) -> WardrobeSummary {
        let own: AvatarOwnership = AvatarOwnership()
        let prices = StorePrices()
        let shown: Set<String> = AvatarParts.shown()
        let worn: AvatarLook = local.avatar
        let pass: SeasonPass = season.pass

        func rarity(_ r: SeasonReward) -> MBRarity? {
            let b: BoxRarity? = GoldCosmetics.cosmetic(r.id)?.rarity ?? r.rarity
            return b.map { (x: BoxRarity) -> MBRarity in MBRarity(x) }
        }

        func avatarItem(_ itemID: String, _ title: String, _ box: BoxRarity, _ isWorn: Bool, _ art: WardrobeArt) -> WardrobeItem {
            let owned: Bool = own.owns(itemID)
            let source: WardrobeSource = WardrobeHow.table[itemID]?.source ?? .other
            return WardrobeItem(id: itemID, title: title, owned: owned, worn: isWorn && owned, how: owned ? "" : own.how(itemID), source: source,
                                rarity: MBRarity(box), art: art, price: owned ? nil : prices.price(itemID))
        }

        func sorted(_ list: [WardrobeItem]) -> [WardrobeItem] {
            WardrobeOrder.sorted(list.map { (i: WardrobeItem) -> WardrobeItem in
                var out: WardrobeItem = i
                out.theme = EventBoxes.home(of: i.id)?.title ?? ""
                return out
            })
        }

        let outfits: [WardrobeItem] = AvatarParts.outfits.filter { (o: OutfitDef) -> Bool in shown.contains(o.itemID) && (CharacterLibrary.isDrawn(o.itemID) || own.owns(o.itemID)) }.map { (o: OutfitDef) -> WardrobeItem in
            avatarItem(o.itemID, o.title, o.rarity, worn.outfit == o.id, .outfit(o.itemID))
        }
        let hairStyles: [WardrobeItem] = AvatarParts.hairStyles.filter { (h: HairStyleDef) -> Bool in shown.contains(h.itemID) }.map { (h: HairStyleDef) -> WardrobeItem in
            var variant: AvatarLook = look
            variant.hair = h.id
            return avatarItem(h.itemID, h.title, h.rarity, worn.hair == h.id, .head(variant))
        }
        let faces: [WardrobeItem] = AvatarParts.toneFaces(look.skin).filter { (f: FaceDef) -> Bool in shown.contains(f.itemID) }.map { (f: FaceDef) -> WardrobeItem in
            var variant: AvatarLook = look
            variant.setFace(f.id)
            return avatarItem(f.itemID, f.title, f.rarity, worn.face == f.id, .head(variant))
        }
        let skins: [WardrobeItem] = AvatarParts.skins.filter { (s: SkinDef) -> Bool in shown.contains(s.itemID) }.map { (s: SkinDef) -> WardrobeItem in
            avatarItem(s.itemID, s.title, s.rarity, worn.skin == s.id, .swatch(Int(s.colour)))
        }
        let colours: [WardrobeItem] = (0..<AvatarParts.hairColours.count).map { (i: Int) -> WardrobeItem in
            WardrobeItem(id: "colour.\(i)", title: "Hair colour \(i + 1)", owned: true, worn: worn.hairColour == i, how: "", source: .other, rarity: nil,
                         art: .swatch(Int(AvatarParts.hairColours[i])))
        }

        func rewards(_ kind: SeasonReward.Kind) -> [WardrobeItem] {
            var seen = Set<String>()
            let equipped: String? = pass.equipped[kind.rawValue]
            let all: [SeasonReward] = (SeasonRewards.all + GoldCosmetics.all.map { (g: GoldCosmetic) -> SeasonReward in g.item })
                .filter { (r: SeasonReward) -> Bool in r.kind == kind && (r.fitsPlayerCard || r.id == equipped) && seen.insert(r.id).inserted }
            return sorted(all.map { (r: SeasonReward) -> WardrobeItem in
                let isOwned: Bool = pass.owned.contains(r.id)
                let entry: WardrobeHow.Entry? = WardrobeHow.table[r.id]
                return WardrobeItem(id: r.id, title: r.title, owned: isOwned, worn: equipped == r.id, how: isOwned ? "" : entry?.how ?? "Not available yet",
                                    source: entry?.source ?? .other, rarity: rarity(r), art: kind == .backdrop ? .backdrop(r) : .flair(r),
                                    price: isOwned ? nil : prices.price(r.id))
            })
        }

        let currentCard: String? = pass.equipped[SeasonPass.profileCardKey]
        let ownedCards: [WardrobeItem] = cabinet.items.compactMap { (i: ArtifactItem) -> WardrobeItem? in
            guard let d = CardCatalog.def(forItem: i.id), d.kind == .profile else { return nil }
            return WardrobeItem(id: i.id, title: d.name, owned: true, worn: currentCard == i.id, how: d.isAnimated ? "Animated" : "", source: .other, rarity: nil, art: .card(d))
        }
        let shutCards: [WardrobeItem] = CardCatalog.all.filter { (d: CardDef) -> Bool in d.kind == .profile && !cabinet.owns(d.id) }.map { (d: CardDef) -> WardrobeItem in
            let entry: WardrobeHow.Entry = WardrobeHow.card(d)
            return WardrobeItem(id: d.id, title: d.name, owned: false, worn: false, how: entry.how, source: entry.source, rarity: nil, art: .card(d))
        }

        let cut: String = CharacterLibrary.cut(face: look.face)
        let extras: [WardrobeItem] = HeadWear.all.filter { (w: HeadWearItem) -> Bool in w.slot != .beard || cut == "m" }.map { (w: HeadWearItem) -> WardrobeItem in
            var variant: AvatarLook = look
            variant.wear = HeadWear.wearing(w.id, over: look.wear)
            let isWorn: Bool = worn.wear.contains(w.id)
            let owned: Bool = !w.isEarned || avatars.headWear.contains(w.id) || isWorn
            return WardrobeItem(id: w.id, title: w.title, owned: owned, worn: isWorn, how: owned ? "" : w.how, source: .other, rarity: nil, art: .head(variant))
        }

        return WardrobeSummary(outfits: sorted(outfits), hairStyles: sorted(hairStyles), hairColours: colours, faces: sorted(faces), skins: skins,
                               backdrops: rewards(.backdrop), cards: sorted(ownedCards + shutCards), flairs: rewards(.richListFlair), extras: extras)
    }
}

extension AvatarLook {
    @MainActor
    func applying(_ item: WardrobeItem) -> AvatarLook {
        var l: AvatarLook = self
        if HeadWear.item(item.id) != nil { l.wear = HeadWear.wearing(item.id, over: l.wear) }
        else if let o = AvatarParts.outfits.first(where: { (x: OutfitDef) -> Bool in x.itemID == item.id }) { l.outfit = o.id }
        else if let h = AvatarParts.hairStyles.first(where: { (x: HairStyleDef) -> Bool in x.itemID == item.id }) { l.hair = h.id }
        else if let f = AvatarParts.faces.first(where: { (x: FaceDef) -> Bool in x.itemID == item.id }) { l.setFace(f.id) }
        else if let s = AvatarParts.skins.first(where: { (x: SkinDef) -> Bool in x.itemID == item.id }) { l.setSkin(s.id) }
        else if item.id.hasPrefix("colour."), let i = Int(item.id.dropFirst(7)) { l.hairColour = i }
        return l
    }
}
