import SwiftUI
import Businesses
import Simulation
#if canImport(UIKit)
import UIKit
#endif

extension ArtLibrary {
    static func catalogueName(_ category: ArtCategory, _ id: String) -> String { "art." + category.rawValue + "." + id }

    #if canImport(UIKit)
    @available(*, deprecated, message: "Decodes on the main thread: use the source and ArtLoaded")
    static func catalogueImage(_ category: ArtCategory, _ id: String) -> UIImage? {
        let key: NSString = (category.rawValue + "." + id) as NSString
        if let hit = catalogue.object(forKey: key) { return hit }
        if missing.object(forKey: key) != nil { return nil }
        let tier: UIImage? = category == .gold ? rewardTierStem(id).flatMap { (stem: String) -> UIImage? in droppedImage(stem) } : nil
        guard let img = droppedImage(category.rawValue + "." + id) ?? tier else {
            missing.setObject(NSNumber(value: true), forKey: key)
            return nil
        }
        catalogue.setObject(img, forKey: key)
        return img
    }

    /// Season gold and XP rewards without their own picture share one by size: a coin pile or a star.
    static func rewardTierStem(_ id: String) -> String? {
        guard let r = SeasonRewards.item(id), r.amount > 0 else { return nil }
        if r.kind == .xp { return "reward.xp." + (r.amount >= 250 ? "250" : "200") }
        guard r.kind == .gold else { return nil }
        let tiers: [Int] = [12, 18, 24, 40, 55]
        let best: Int = tiers.min { (a: Int, b: Int) -> Bool in abs(a - r.amount) < abs(b - r.amount) } ?? 12
        return "reward.gold.\(best)"
    }

    private static let catalogue = NSCache<NSString, UIImage>()
    private static let dropped = NSCache<NSString, UIImage>()
    /// Names already looked up and not found, so emblems do not hit the file system on every redraw.
    private static let missing = NSCache<NSString, NSNumber>()

    @available(*, deprecated, message: "Decodes on the main thread: use the source and ArtLoaded")
    static func droppedImage(_ name: String) -> UIImage? {
        let key: NSString = name as NSString
        if let hit = dropped.object(forKey: key) { return hit }
        if missing.object(forKey: ("file." + name) as NSString) != nil { return nil }
        // Cut-out art is PNG; opaque photos are JPEG to keep the bundle small.
        let stem: String = (Bundle.main.resourcePath ?? "") + "/Content/art/" + name
        guard !name.isEmpty, let raw = UIImage(contentsOfFile: stem + ".png") ?? UIImage(contentsOfFile: stem + ".jpg") else {
            missing.setObject(NSNumber(value: true), forKey: ("file." + name) as NSString)
            return nil
        }
        // Decoded once here and kept, instead of being decoded again on the main thread each time it is drawn.
        let img: UIImage = raw.preparingForDisplay() ?? raw
        dropped.setObject(img, forKey: key)
        return img
    }

    static func catalogueSource(_ category: ArtCategory, _ id: String) -> ArtSource? {
        let name = catalogueName(category, id)
        if ArtCatalogue.has(name) { return .catalogue(name) }
        if let url = ArtIndex.url(category.rawValue + "." + id) { return .file(url) }
        if category == .gold, let stem = rewardTierStem(id), let url = ArtIndex.url(stem) { return .file(url) }
        return nil
    }
    #endif
}

struct ItemArt: View {
    var category: ArtCategory
    var id: String
    var rarity: BoxRarity? = nil
    var colors: [UInt32] = []
    var size: CGFloat = 44
    var wide: Bool = false
    var shape: EmblemShape? = nil

    init(category: ArtCategory, id: String, rarity: BoxRarity? = nil, colors: [UInt32] = [], size: CGFloat = 44, wide: Bool = false, shape: EmblemShape? = nil) {
        self.category = category; self.id = id; self.rarity = rarity; self.colors = colors; self.size = size; self.wide = wide; self.shape = shape
    }

    init(trade id: String, size: CGFloat = 44, shape: EmblemShape? = nil) {
        self.init(category: .trade, id: id, size: size, shape: shape)
    }

    init(artifact def: ArtifactDef, size: CGFloat = 44) {
        self.init(category: .artifact, id: def.id, rarity: def.rarity, size: size)
    }

    init(box kind: BoxKind, size: CGFloat = 44) {
        let r: BoxRarity = kind == .grand || kind == .cardElite || kind == .eventElite ? .epic : (kind == .cabinet || kind == .cardPremium || kind == .eventPremium ? .rare : .common)
        self.init(category: .box, id: kind.rawValue, rarity: r, size: size)
    }

    init(reward r: SeasonReward, rarity: BoxRarity? = nil, size: CGFloat = 44, wide: Bool = false) {
        self.init(category: ItemArt.category(of: r), id: r.id, rarity: rarity ?? r.rarity ?? (r.premium ? .rare : nil), colors: r.colors, size: size, wide: wide)
    }

    init(cosmetic c: GoldCosmetic, size: CGFloat = 44, wide: Bool = false) {
        self.init(reward: c.item, rarity: c.rarity, size: size, wide: wide)
    }

    init(avatar id: String, size: CGFloat = 44) {
        let def: AvatarDef? = AvatarCatalog.def(id)
        self.init(category: .avatar, id: id, rarity: def?.tier, size: size, shape: .round)
    }

    static func category(of r: SeasonReward) -> ArtCategory {
        switch r.kind {
        case .badge: return .badge
        case .theme: return .theme
        case .namePlate: return .namePlate
        case .backdrop, .screenBackground: return .backdrop
        case .bankCard: return .artifact
        case .saveSlot: return .saveSlot
        case .advisorLine: return .advisor
        case .richListFlair: return .flair
        case .tradePlate: return .tradePlate
        case .outfit: return .outfit
        case .face: return .face
        case .hair: return .hair
        case .skin: return .skin
        case .box: return .box
        case .profileCard, .companyCard, .artifact: return .artifact
        case .gold, .xp: return .gold
        }
    }

    var hasArt: Bool { EmblemCatalog.spec(category: category, id: id, colors: colors) != nil || suppliedSource != nil }

    private var resolved: EmblemSpec? {
        guard var spec = EmblemCatalog.spec(category: category, id: id, colors: colors) ?? (suppliedSource != nil ? EmblemCatalog.neutral : nil) else { return nil }
        if let s = shape { spec.shape = s }
        return spec
    }

    private var emblemWidth: CGFloat { wide ? (size * 1.6).rounded() : size }

    var body: some View {
        if let spec = resolved {
            ArtLoaded(source: suppliedSource, size: CGSize(width: emblemWidth, height: size)) { phase in
                switch phase {
                case .loading:
                    ArtPlaceholder(shape: spec.shape == .round ? .round : .rounded(0.22)).frame(width: emblemWidth, height: size)
                case .image, .missing:
                    EmblemView(spec: spec, frame: EmblemFrame(rarity), size: size, wide: wide, picture: phase.image)
                }
            }
        }
    }

    private var suppliedSource: ArtSource? {
        #if canImport(UIKit)
        return ArtLibrary.catalogueSource(category, id)
        #else
        return nil
        #endif
    }
}

enum ArtAsset {
    #if canImport(UIKit)
    static func source(_ name: String) -> ArtSource? {
        guard !name.isEmpty else { return nil }
        if ArtCatalogue.has(name) { return .catalogue(name) }
        return ArtIndex.url(name).map { ArtSource.file($0) }
    }

    @available(*, deprecated, message: "Decodes on the main thread: use the source and ArtLoaded")
    static func uiImage(_ name: String) -> UIImage? {
        guard !name.isEmpty else { return nil }
        return UIImage(named: name) ?? ArtLibrary.droppedImage(name)
    }
    #endif

    static func exists(_ name: String) -> Bool {
        #if canImport(UIKit)
        return source(name) != nil
        #else
        return false
        #endif
    }

    /// The picture of an equipment item. Ids shared by several trades can point at a better picture for one trade ("trade.id").
    static func equipment(_ id: String, trade: String = "") -> String {
        "equipment." + (equipmentAlias[trade + "." + id] ?? equipmentAlias[id] ?? id)
    }

    /// Items whose own picture shows something else: the picture that fits, some drawn for one trade.
    private static let equipmentAlias: [String: String] = [
        "kit": "kitch", "tbar": "ilift", "ilift": "tbar",
        "carclean.wash": "carclean.wash", "fuelstation.wash": "fuelstation.wash", "trucking.wash": "trucking.wash",
        "farm.dry": "farm.dry", "hotel.lift": "hotel.lift", "plumber.cam": "plumber.cam", "plumber.tools": "plumber.tools",
        "dental.cad": "dental.cad", "wh3pl.rack": "palletrack", "wholesale.rack": "palletrack", "hardware.rack": "palletrack",
        "skires.groom": "igroom",
        "skires.chair": "tbar", "photo.cam": "photo", "laundry.wash": "laun", "laundry.dry": "laun",
        "trucking.truck": "dtruck", "wholesale.truck": "dtruck", "electrician.lift": "lad", "mktg.tools": "crm",
    ]

    static func cellFallback(_ equipmentID: String, group: String, seed: String) -> String {
        exists(equipment(equipmentID)) ? "" : (ArtLibrary.itemKey(group: group, familyKey: equipmentID, seed: seed) ?? "")
    }
}

private struct EquipmentTradeKey: EnvironmentKey {
    static let defaultValue: String = ""
}

extension EnvironmentValues {
    /// The trade of the company whose equipment is listed, for trade-specific equipment pictures.
    var equipmentTrade: String {
        get { self[EquipmentTradeKey.self] }
        set { self[EquipmentTradeKey.self] = newValue }
    }
}

struct SlotImage: View {
    var asset: String
    var glyph: String
    var size: CGFloat = 36

    private var source: ArtSource? {
        #if canImport(UIKit)
        return ArtAsset.source(asset)
        #else
        return nil
        #endif
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        ArtImage(source: source, size: CGSize(width: size, height: size), shape: .rounded(0.22)) {
            ZStack {
                shape.fill(Theme.inkFaint.opacity(0.14))
                LedgerGlyph(glyph: glyph, size: size * 0.5, tint: Theme.inkFaint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct LogoBadge: View {
    var logoID: String
    var size: CGFloat = 36
    var glyph: String = Glyph.home

    var body: some View {
        SlotImage(asset: LogoCatalogue.logo(logoID)?.asset ?? "", glyph: glyph, size: size)
    }
}
