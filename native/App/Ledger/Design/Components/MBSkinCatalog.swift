import SwiftUI
import Simulation

enum MBSkinKind: Sendable {
    case bankCard, screenBackground
}

enum MBSkinSource: Equatable, Sendable {
    case free
    case level(Int)
    case season(number: Int, tier: Int, premium: Bool)
    case store(gold: Int)
    case chest(MBRarity)
    case eventChest(theme: String)

    var line: String {
        switch self {
        case .free: return "Yours from the start"
        case .level(let n): return "Reach level \(n)"
        case .season(let number, let tier, let premium):
            return "Season Pass season \(number), step \(tier)" + (premium ? " (premium)" : "")
        case .store(let gold): return "\(gold) gold in the Store"
        case .chest: return "Drops from chests"
        case .eventChest(let theme): return "Drops from the \(theme.capitalized) event chest"
        }
    }
}

struct MBSkinItem: Equatable, Sendable, Identifiable {
    let id: String
    let kind: MBSkinKind
    let title: String
    let rarity: MBRarity
    let source: MBSkinSource
    let art: MBArtKey?
    let theme: String?
}

enum MBSkinCatalog {
    static let defaultBackground = MBSkinItem(id: "screen.default", kind: .screenBackground, title: "Midnight", rarity: .common,
                                              source: .free, art: nil, theme: nil)

    static let cards: [MBSkinItem] = everything.filter { $0.kind == .bankCard }
    static let backgrounds: [MBSkinItem] = everything.filter { $0.kind == .screenBackground }

    private static let everything: [MBSkinItem] = {
        var seen = Set<String>()
        var out: [MBSkinItem] = []
        for r in GoldCosmetics.everything.map(\.item) + SeasonRewards.everything {
            guard let kind = skinKind(r.kind), seen.insert(r.id).inserted else { continue }
            let source = source(of: r)
            var theme: String? = nil
            if case .eventChest(let t) = source { theme = t }
            out.append(MBSkinItem(id: r.id, kind: kind, title: r.title, rarity: MBRarity(r.rarity ?? .common), source: source,
                                  art: art(of: r), theme: theme))
        }
        return out
    }()

    static func item(_ id: String) -> MBSkinItem? {
        everything.first { $0.id == id }
    }

    static func skin(_ id: String?) -> MBBankCardSkin {
        guard let id, let item = cards.first(where: { $0.id == id }) else { return .standard }
        return MBBankCardSkin(id: item.id, title: item.title, rarity: item.rarity, art: item.art, tint: nil)
    }

    static func background(_ id: String?) -> MBSkinItem {
        guard let id, let item = backgrounds.first(where: { $0.id == id }) else { return defaultBackground }
        return item
    }

    static func unlockLine(_ item: MBSkinItem, level: Int, ownsPass: Bool) -> String {
        switch item.source {
        case .free: return item.source.line
        case .level(let n) where level >= n: return "Unlocked at level \(n)"
        default: return item.source.line
        }
    }

    private static func art(of r: SeasonReward) -> MBArtKey? {
        #if canImport(UIKit)
        if r.kind == .screenBackground, let tall = CosmeticArt.tallStem(r) { return .file(tall) }
        #endif
        return r.art.isEmpty ? ownArt(r) : .file(artName(r.art))
    }

    private static func ownArt(_ r: SeasonReward) -> MBArtKey? {
        let name: String = (r.kind == .bankCard ? "artifact." : "backdrop.") + r.id
        return ArtAsset.exists(name) ? .file(name) : nil
    }

    private static func artName(_ raw: String) -> String {
        ArtAsset.exists(raw) ? raw : "backdrop." + raw
    }

    private static func skinKind(_ kind: SeasonReward.Kind) -> MBSkinKind? {
        switch kind {
        case .bankCard: return .bankCard
        case .screenBackground: return .screenBackground
        default: return nil
        }
    }

    private static func source(of r: SeasonReward) -> MBSkinSource {
        if let s = SeasonRewards.everything.first(where: { $0.id == r.id }) {
            return .season(number: s.season, tier: s.tier, premium: s.premium)
        }
        guard let c = GoldCosmetics.cosmetic(r.id) else { return .free }
        switch c.source {
        case .free: return .free
        case .level: return .level(Int(c.value) ?? 0)
        case .store: return .store(gold: c.price ?? 0)
        case .box: return .chest(MBRarity(c.rarity))
        case .event: return .eventChest(theme: r.theme)
        case .season, .collection, .plan, .gift, .rank, .mission: return .free
        }
    }
}
