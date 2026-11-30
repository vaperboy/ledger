import Foundation
import GameCore

public struct SeasonReward: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable {
        case badge, theme, namePlate, backdrop, saveSlot, advisorLine, richListFlair, tradePlate
        case box, gold
        case outfit, face, hair, skin
        case profileCard, companyCard
        case artifact, xp
        case bankCard, screenBackground
        public var isEquippable: Bool { self == .theme || self == .namePlate || self == .backdrop || self == .richListFlair || self == .tradePlate || self == .bankCard || self == .screenBackground }
        public var label: String {
            switch self {
            case .badge: return "Badge"
            case .theme: return "App theme"
            case .namePlate: return "Name plate"
            case .backdrop: return "Backdrop"
            case .saveSlot: return "Save slot"
            case .advisorLine: return "Advisor line"
            case .richListFlair: return "Rich-list flair"
            case .tradePlate: return "Trade-name plate"
            case .outfit: return "Outfit"
            case .face: return "Face"
            case .hair: return "Hair style"
            case .skin: return "Skin tone"
            case .box: return "Box"
            case .gold: return "Gold"
            case .profileCard: return "Profile card"
            case .companyCard: return "Company card"
            case .artifact: return "Artifact"
            case .xp: return "XP boost"
            case .bankCard: return "Bank card"
            case .screenBackground: return "Screen background"
            }
        }
    }
    public var id: String
    public var tier: Int
    public var premium: Bool
    public var kind: Kind
    public var title: String
    public var detail: String
    public var colors: [UInt32] = []
    public var amount: Int = 0
    public var season: Int = 1
    public var theme: String = ItemThemes.classicID
    public var founderEdition: Bool = false
    public var accountBound: Bool = false
    public var rarity: BoxRarity?
    /// Art slot, for example avatar.body.suit or plate.brass. Empty for items without a picture slot.
    public var art: String = ""
    /// How a name plate is drawn (ribbon, chalkboard, wood, ...). Empty when the file gives none.
    public var style: String = ""
    /// Legendary items have a short looping clip (`anim` slot, shown large) besides the still.
    public var animated: Bool = false
    /// neon (flashy colour) or cool (subtle shimmer); only describes the clip.
    public var animStyle: String = ""
    public var anim: String = ""
    /// Where a backdrop goes: behind the player card or behind a company. Nil for every other kind.
    public var use: Use?

    public enum Use: String, Sendable { case profile, company }

    /// A backdrop's use from the content file; a backdrop the file gives none goes to the player card.
    static func parseUse(_ kind: Kind, _ raw: String) -> Use? {
        kind == .backdrop ? (Use(rawValue: raw) ?? .profile) : nil
    }

    /// The name of what it is, as every list, preview and box result shows it: "Profile backdrop" or "Company backdrop" for backdrops.
    public var kindLabel: String {
        switch use {
        case .profile: return "Profile backdrop"
        case .company: return "Company backdrop"
        case nil: return kind.label
        }
    }

    /// False for a company backdrop, which never goes on the player card.
    public var fitsPlayerCard: Bool { use != .company }
    /// False for a profile backdrop, which never goes behind a company.
    public var fitsCompany: Bool { kind == .backdrop && use != .profile }
}

public enum SeasonRewards {
    /// Every reward of every season file, including seasons that have not started. For lookups of ids only.
    public static let everything: [SeasonReward] = SeasonCatalog.all.flatMap { (s: SeasonDef) -> [SeasonReward] in s.rewards }

    /// Rewards of seasons that are live today; a future season shows nowhere.
    public static var all: [SeasonReward] { visible() }

    public static func visible(today: Int = SeasonCatalog.today()) -> [SeasonReward] {
        let hidden: Set<Int> = Set(SeasonCatalog.all.filter { !SeasonCatalog.isLive($0.number, today: today) }.map { $0.number })
        return everything.filter { !hidden.contains($0.season) }
    }

    static func parse(_ e: JSONValue, season: Int, theme: String, founder: Bool) -> SeasonReward {
        var r: SeasonReward = entry(e)
        r.season = season
        if r.kind == .profileCard || r.kind == .companyCard, let d = CardCatalog.def(r.id) {
            r.theme = d.theme
            r.founderEdition = d.founderEdition
        } else {
            r.theme = ItemThemes.id(e, fallback: theme)
            r.founderEdition = e["founderEdition"].isNull ? founder : e["founderEdition"].bool
        }
        r.accountBound = e["bound"].bool
        r.art = e["art"].string
        r.style = e["style"].string
        r.animated = e["animated"].bool
        r.animStyle = e["animStyle"].string
        r.anim = e["anim"].string
        if r.kind == .profileCard || r.kind == .companyCard || r.kind == .artifact {
            r.rarity = CardCatalog.def(r.id)?.rarity ?? ArtifactCatalog.defs.first(where: { (d: ArtifactDef) -> Bool in d.id == r.id })?.rarity
        } else if !e["rarity"].isNull {
            r.rarity = ContentFile.rarity(e["rarity"].string)
        }
        return r
    }

    private static func entry(_ e: JSONValue) -> SeasonReward {
        let id: String = e["id"].string
        let tier: Int = e["tier"].int
        let prem: Bool = e["premium"].bool
        switch e["kind"].string {
        case "card": return k(e["card"].string, tier, prem)
        case "box": return b(id, tier, prem, e["amount"].int)
        case "gold": return g(id, tier, prem, e["amount"].int)
        case "artifact": return a(e["artifact"].string, tier, prem)
        case "xp": return x(id, tier, prem, e["amount"].int)
        default:
            let kind: SeasonReward.Kind = SeasonReward.Kind(rawValue: e["kind"].string) ?? .badge
            var r = SeasonReward(id: id, tier: tier, premium: prem, kind: kind,
                                 title: e["title"].string, detail: e["detail"].string, colors: ContentFile.colors(e["colors"]))
            r.use = SeasonReward.parseUse(kind, e["use"].string)
            return r
        }
    }

    public static func reward(_ track: SeasonPass.Track, tier: Int, season: Int = 1, today: Int = SeasonCatalog.today()) -> SeasonReward? {
        guard let def = SeasonCatalog.active(season), SeasonCatalog.isLive(def.number, today: today) else { return nil }
        return def.rewards.first { $0.tier == tier && $0.premium == (track == .premium) }
    }

    private static func b(_ id: String, _ tier: Int, _ prem: Bool, _ count: Int) -> SeasonReward {
        SeasonReward(id: id, tier: tier, premium: prem, kind: .box, title: count == 1 ? "Season box" : "\(count) Season boxes",
                     detail: "Free to open in the Store; it holds a cosmetic, an artifact, a little gold or, rarely, cash. Odds are shown before you open it.", amount: count)
    }

    private static func k(_ defID: String, _ tier: Int, _ prem: Bool) -> SeasonReward {
        let d: CardDef? = CardCatalog.def(defID)
        let company: Bool = d?.kind == .company
        return SeasonReward(id: defID, tier: tier, premium: prem, kind: company ? .companyCard : .profileCard, title: d?.name ?? "Card",
                            detail: (company ? "A numbered company card with its own colours and logo. " : "A numbered profile card for your profile page. ") + "It joins your cabinet, can be sold at auction, and is set in Your look.",
                            colors: d?.colors ?? [])
    }

    private static func a(_ defID: String, _ tier: Int, _ prem: Bool) -> SeasonReward {
        let d: ArtifactDef? = ArtifactCatalog.defs.first { $0.id == defID }
        return SeasonReward(id: defID, tier: tier, premium: prem, kind: .artifact, title: d?.name ?? "Artifact",
                            detail: (d?.note ?? "") + " It joins your cabinet as a numbered piece and can be sold at auction.")
    }

    private static func x(_ id: String, _ tier: Int, _ prem: Bool, _ xp: Int) -> SeasonReward {
        SeasonReward(id: id, tier: tier, premium: prem, kind: .xp, title: "\(xp) XP boost",
                     detail: "Added to your Season Pass XP at once. It lifts you towards the next tier and ignores the daily cap.", amount: xp)
    }

    private static func g(_ id: String, _ tier: Int, _ prem: Bool, _ gold: Int) -> SeasonReward {
        SeasonReward(id: id, tier: tier, premium: prem, kind: .gold, title: "\(gold) gold",
                     detail: "Gold buys cosmetics, boxes and comfort in the Store. It also buys in-game money.", amount: gold)
    }
}
