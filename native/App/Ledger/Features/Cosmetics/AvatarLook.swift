import SwiftUI
import Simulation

struct AvatarLook: Equatable, Hashable, Sendable {
    var face: Int = AvatarParts.firstFace
    var hair: String = "short"
    var hairColour: Int = 0
    var outfit: String = AvatarParts.defaultOutfit
    var wear: [String] = []

    var skin: String {
        get { AvatarParts.tone(ofFace: face) }
        set { face = AvatarParts.face(tone: newValue, variant: AvatarParts.variant(ofFace: face)) ?? face }
    }

    var code: String {
        let h: String = AvatarParts.legacyHair.firstIndex(of: hair).map { (i: Int) -> String in String(i) } ?? hair
        return "\(face),\(h),\(hairColour),\(outfit)"
    }

    init(face: Int = AvatarParts.firstFace, hair: String = "short", hairColour: Int = 0, outfit: String = AvatarParts.defaultOutfit, skin: String = "", wear: [String] = []) {
        self.face = AvatarParts.resolvedFace(face, skin: skin)
        self.hair = AvatarParts.hair(hair) == nil ? "short" : hair
        self.hairColour = AvatarParts.clamp(hairColour, AvatarParts.hairColours.count)
        self.outfit = AvatarParts.outfit(outfit) == nil ? AvatarParts.defaultOutfit : outfit
        self.wear = HeadWear.clean(wear)
    }

    init?(code: String) {
        let parts: [Substring] = code.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 4 || parts.count == 5, let f = Int(parts[0]), let c = Int(parts[2]) else { return nil }
        let hairKey: String = Int(parts[1]).map { (i: Int) -> String in AvatarParts.legacyHair[AvatarParts.clamp(i, AvatarParts.legacyHair.count)] } ?? String(parts[1])
        var tone: String = ""
        if parts.count == 5, Int(parts[4]) == nil { tone = String(parts[4]) }
        self.init(face: f, hair: hairKey, hairColour: c, outfit: String(parts[3]), skin: tone)
    }

    static func generated(for name: String) -> AvatarLook {
        let h: Int = EmblemCatalog.hash("look" + name)
        let faces: [FaceDef] = AvatarParts.faces.filter { (f: FaceDef) -> Bool in AvatarParts.isFree(f.itemID) }
        let hairs: [HairStyleDef] = AvatarParts.hairStyles.filter { (x: HairStyleDef) -> Bool in AvatarParts.isFree(x.itemID) }
        let outfits: [OutfitDef] = AvatarParts.outfits.filter { (o: OutfitDef) -> Bool in AvatarParts.isFree(o.itemID) }
        var look: AvatarLook = AvatarLook(face: faces.isEmpty ? AvatarParts.firstFace : faces[h % faces.count].id,
                          hair: hairs.isEmpty ? "short" : hairs[(h / 11) % hairs.count].id,
                          hairColour: 0,
                          outfit: outfits.isEmpty ? AvatarParts.defaultOutfit : outfits[(h / 1009) % outfits.count].id)
        look.hairColour = AvatarParts.naturalHairColour(face: look.face, seed: h / 101)
        return look
    }

    mutating func setFace(_ n: Int) {
        let natural: Bool = hairColour == AvatarParts.naturalHairColour(face: face)
        face = n
        if natural { hairColour = AvatarParts.naturalHairColour(face: n) }
    }

    mutating func setSkin(_ tone: String) {
        let natural: Bool = hairColour == AvatarParts.naturalHairColour(face: face)
        skin = tone
        if natural { hairColour = AvatarParts.naturalHairColour(face: face) }
    }
}

struct FaceDef: Identifiable, Equatable {
    var id: Int
    var itemID: String
    var title: String
    var rarity: BoxRarity
    var tone: String
    var variant: Int
}

struct HairStyleDef: Identifiable, Equatable {
    var id: String
    var itemID: String
    var title: String
    var rarity: BoxRarity
}

struct SkinDef: Identifiable, Equatable {
    var id: String
    var itemID: String
    var title: String
    var rarity: BoxRarity
    var colour: UInt32
}

struct OutfitDef: Identifiable, Equatable {
    var id: String
    var itemID: String
    var title: String
    var rarity: BoxRarity
    var main: UInt32
    var trim: UInt32
}

enum AvatarParts {
    static let defaultOutfit = "shirt"
    static let legacyHair: [String] = ["short", "side", "buzz", "long", "bun", "curly", "tail", "bald"]

    private static let rows: [SeasonReward] = GoldCosmetics.everything.map { (c: GoldCosmetic) -> SeasonReward in c.item } + SeasonRewards.everything

    private static func list(_ kind: SeasonReward.Kind) -> [SeasonReward] {
        var seen = Set<String>()
        return rows.filter { (r: SeasonReward) -> Bool in r.kind == kind && seen.insert(r.id).inserted }
    }

    private static func key(_ id: String, _ prefix: String) -> String { id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : id }

    private static func rarity(_ r: SeasonReward) -> BoxRarity { r.rarity ?? GoldCosmetics.cosmetic(r.id)?.rarity ?? .common }

    private static func order(_ a: BoxRarity, _ b: BoxRarity, _ x: String, _ y: String) -> Bool { a == b ? x < y : a < b }

    static let faceTones: [String] = ["fair", "light", "olive", "tan", "brown", "deep"]
    static let firstFace = 100
    static let facesPerTone = 4

    static let faces: [FaceDef] = list(.face).compactMap { (r: SeasonReward) -> FaceDef? in
        guard let n = Int(key(r.id, "face.")), !tone(ofFace: n).isEmpty else { return nil }
        return FaceDef(id: n, itemID: r.id, title: r.title, rarity: rarity(r), tone: tone(ofFace: n), variant: variant(ofFace: n))
    }.sorted { (a: FaceDef, b: FaceDef) -> Bool in a.id < b.id }

    static func tone(ofFace n: Int) -> String {
        let i: Int = (n - firstFace) / facesPerTone
        return n >= firstFace && i < faceTones.count ? faceTones[i] : ""
    }

    static func variant(ofFace n: Int) -> Int { n >= firstFace ? (n - firstFace) % facesPerTone : 0 }

    static func face(tone: String, variant: Int) -> Int? {
        guard let i = faceTones.firstIndex(of: tone) else { return nil }
        let n: Int = firstFace + i * facesPerTone + clamp(variant, facesPerTone)
        return face(n) == nil ? nil : n
    }

    static func toneFaces(_ tone: String) -> [FaceDef] { faces.filter { (f: FaceDef) -> Bool in f.tone == tone } }

    private static let earlierFaceTone: [String] = ["fair", "light", "tan", "brown"]
    private static let earlierFaceVariant: [Int] = [0, 2, 3, 0, 1, 2, 1, 3, 0, 1, 0, 1, 0, 3, 1, 2]
    private static let earlierTone: [String: String] = ["porcelain": "fair", "sand": "light"]

    static func resolvedFace(_ n: Int, skin: String) -> Int {
        if face(n) != nil { return n }
        let fallback: Int = faces.first?.id ?? firstFace
        guard n >= 0, n < earlierFaceVariant.count else { return fallback }
        let key: String = earlierTone[skin] ?? skin
        let tone: String = faceTones.contains(key) ? key : earlierFaceTone[n % earlierFaceTone.count]
        return face(tone: tone, variant: earlierFaceVariant[n]) ?? fallback
    }

    static let hairStyles: [HairStyleDef] = list(.hair).map { (r: SeasonReward) -> HairStyleDef in
        HairStyleDef(id: key(r.id, "hair."), itemID: r.id, title: r.title, rarity: rarity(r))
    }.sorted { (a: HairStyleDef, b: HairStyleDef) -> Bool in order(a.rarity, b.rarity, a.title, b.title) }

    static let skins: [SkinDef] = list(.skin).map { (r: SeasonReward) -> SkinDef in
        SkinDef(id: key(r.id, "skin."), itemID: r.id, title: r.title, rarity: rarity(r), colour: r.colors.first ?? 0xE0B48E)
    }.filter { (s: SkinDef) -> Bool in faceTones.contains(s.id) }
        .sorted { (a: SkinDef, b: SkinDef) -> Bool in (faceTones.firstIndex(of: a.id) ?? 0) < (faceTones.firstIndex(of: b.id) ?? 0) }

    static let outfits: [OutfitDef] = list(.outfit).map { (r: SeasonReward) -> OutfitDef in
        OutfitDef(id: key(r.id, "outfit."), itemID: r.id, title: r.title, rarity: rarity(r),
                  main: r.colors.first ?? 0x6B6F78, trim: r.colors.count > 1 ? r.colors[1] : 0xE6E0D0)
    }.sorted { (a: OutfitDef, b: OutfitDef) -> Bool in order(a.rarity, b.rarity, a.title, b.title) }

    static let hairColours: [UInt32] = [0x1E1B1A, 0x4A3426, 0x7A4B2A, 0xD9B96C, 0xB5532C, 0x9A9A9A, 0xE8E4DC, 0x3C8C84]
    static let naturalHairColours: [Int] = [0, 1, 2, 3, 4]

    private static let toneHair: [String: [Int]] = ["fair": [2, 1, 3, 4], "light": [0, 1, 0, 2], "olive": [0, 0, 1, 0],
                                                    "tan": [0, 1, 0, 1], "brown": [0, 0, 0, 1], "deep": [0, 0, 0, 0]]

    static func naturalHairColour(face n: Int, seed: Int = 0) -> Int {
        let list: [Int] = toneHair[tone(ofFace: n)] ?? [0, 1]
        return list[(variant(ofFace: n) + max(0, seed)) % list.count]
    }

    static func face(_ n: Int) -> FaceDef? { faces.first { $0.id == n } }
    static func hair(_ key: String) -> HairStyleDef? { hairStyles.first { $0.id == key } }
    static func skin(_ key: String) -> SkinDef? { skins.first { $0.id == key } }
    static func outfit(_ key: String) -> OutfitDef? { outfits.first { $0.id == key } }

    static func isFree(_ itemID: String) -> Bool { GoldCosmetics.cosmetic(itemID)?.source == .free }

    static func shown() -> Set<String> { Set(CosmeticCatalog.entries().map { (e: CatalogEntry) -> String in e.id }) }

    static func clamp(_ n: Int, _ count: Int) -> Int { max(0, min(count - 1, n)) }

    static func hairColour(_ i: Int) -> Color { MB.swatch(hairColours[clamp(i, hairColours.count)]) }
}

@MainActor
struct AvatarOwnership {
    private let owned: Set<String>
    private let drops: [String: String]

    init() {
        let m: AvatarModel = AvatarModel.shared
        let earned: Set<String> = CosmeticCatalog.earned(level: m.bestLevel, bestRank: m.bestRank, goalRewards: Array(m.earnedBadges))
        let reached: Set<String> = earned.union(LevelRewards.outfits(upTo: m.bestLevel)).filter { GoldCosmetics.isDrawn($0) }
        owned = reached.union(m.keptOutfits).union(SeasonModel.shared.pass.owned)
        drops = Dictionary(CosmeticCatalog.entries().map { (e: CatalogEntry) -> (String, String) in (e.id, e.drop) }, uniquingKeysWith: { (a: String, _: String) -> String in a })
    }

    func owns(_ itemID: String) -> Bool { owned.contains(itemID) }

    func how(_ itemID: String) -> String { drops[itemID] ?? "Not available yet" }
}

struct ProfileLookCode {
    static let keys: [(kind: String, short: String)] = [("backdrop", "bd"), ("namePlate", "np"), ("richListFlair", "fl"), ("theme", "fr"), ("profileCard", "pc")]

    static let maxLength = 240

    static let shelfSlots = 6

    static let collectionSlots = 5

    static func encode(avatar: AvatarLook, worn: [String: String], badges: [String], shelf: [String] = [], trophies: Int = 0, collection: [String] = []) -> String {
        var parts: [String] = [avatar.code]
        var length: Int = avatar.code.count
        func add(_ part: String) {
            guard length + 1 + part.count <= maxLength else { return }
            parts.append(part)
            length += 1 + part.count
        }
        if !avatar.wear.isEmpty { add("wr=" + avatar.wear.joined(separator: ",")) }
        for k in keys {
            guard let id = worn[k.kind], !id.isEmpty else { continue }
            let shareable: String = k.kind == "profileCard" ? CardCatalog.defID(ofItem: id) : id
            if isSafe(shareable) { add(k.short + "=" + shareable) }
        }
        let safe: [String] = badges.filter { isSafe($0) }.prefix(3).map { $0 }
        if !safe.isEmpty { add("bg=" + safe.joined(separator: ",")) }
        if trophies > 0 { add("tr=\(trophies)") }
        let owned: [String] = collection.filter { isSafe($0) }.prefix(collectionSlots).map { $0 }
        if !owned.isEmpty { add("lx=" + owned.joined(separator: ",")) }
        var picks: [String] = shelf.filter { isSafe($0) }.prefix(shelfSlots).map { $0 }
        while !picks.isEmpty, length + 4 + picks.joined(separator: ",").count > maxLength { picks.removeLast() }
        if !picks.isEmpty { add("sh=" + picks.joined(separator: ",")) }
        return parts.joined(separator: "|")
    }

    static func decode(_ text: String?) -> (avatar: AvatarLook, worn: [String: String], badges: [String], shelf: [String], trophies: Int, collection: [String])? {
        guard let text, !text.isEmpty else { return nil }
        let segments: [Substring] = text.split(separator: "|", omittingEmptySubsequences: true)
        guard let first = segments.first, var avatar = AvatarLook(code: String(first)) else { return nil }
        var worn: [String: String] = [:]
        var badges: [String] = []
        var shelf: [String] = []
        var trophies = 0
        var collection: [String] = []
        for seg in segments.dropFirst() {
            let kv: [Substring] = seg.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: true)
            guard kv.count == 2 else { continue }
            let key: String = String(kv[0])
            let value: String = String(kv[1])
            if key == "wr" { avatar.wear = HeadWear.clean(value.split(separator: ",").map { String($0) }) }
            else if key == "bg" { badges = value.split(separator: ",").map { String($0) } }
            else if key == "sh" { shelf = value.split(separator: ",").prefix(shelfSlots).map { String($0) } }
            else if key == "lx" { collection = value.split(separator: ",").prefix(collectionSlots).map { String($0) } }
            else if key == "tr" { trophies = max(0, min(9_999, Int(value) ?? 0)) }
            else { for k in keys where k.short == key { worn[k.kind] = value } }
        }
        return (avatar, worn, badges, shelf, trophies, collection)
    }

    private static func isSafe(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 40 && id.unicodeScalars.allSatisfy { (s: Unicode.Scalar) -> Bool in
            (s.value >= 97 && s.value <= 122) || (s.value >= 48 && s.value <= 57) || s == "." || s == "_" || s == "-"
        }
    }
}
