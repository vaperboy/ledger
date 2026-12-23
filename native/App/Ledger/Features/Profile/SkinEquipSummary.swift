import Foundation
import Simulation

struct SkinTile: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var rarity: MBRarity
    var owned: Bool
    var equipped: Bool
    var unlockLine: String
    var art: MBArtKey?
    var price: Int?
}

struct SkinEquipSummary: Equatable, Sendable {
    var cards: [SkinTile]
    var backgrounds: [SkinTile]
    var equippedCard: String
    var equippedBackground: String

    static let cardKey = SeasonReward.Kind.bankCard.rawValue
    static let backgroundKey = SeasonReward.Kind.screenBackground.rawValue

    static func make(_ pass: SeasonPass, level: Int, ownsPass: Bool) -> SkinEquipSummary {
        let card: String = pass.equipped[cardKey] ?? MBBankCardSkin.standard.id
        let ground: String = pass.equipped[backgroundKey] ?? MBSkinCatalog.defaultBackground.id
        return SkinEquipSummary(
            cards: tiles(MBSkinCatalog.cards, pass: pass, equipped: card, level: level, ownsPass: ownsPass),
            backgrounds: tiles(MBSkinCatalog.backgrounds, pass: pass, equipped: ground, level: level, ownsPass: ownsPass),
            equippedCard: card, equippedBackground: ground)
    }

    private static func tiles(_ items: [MBSkinItem], pass: SeasonPass, equipped: String, level: Int, ownsPass: Bool) -> [SkinTile] {
        let all: [SkinTile] = items.map { (item: MBSkinItem) -> SkinTile in
            let free: Bool = item.source == .free
            var price: Int? = nil
            if case .store(let gold) = item.source { price = gold }
            return SkinTile(id: item.id, title: item.title, rarity: item.rarity, owned: free || pass.owns(item.id, level: level),
                            equipped: item.id == equipped, unlockLine: MBSkinCatalog.unlockLine(item, level: level, ownsPass: ownsPass),
                            art: item.art, price: price)
        }
        let open: [SkinTile] = all.filter { $0.owned }
        let shut: [SkinTile] = all.filter { !$0.owned }.sorted { $0.rarity < $1.rarity }
        return open + shut
    }
}
