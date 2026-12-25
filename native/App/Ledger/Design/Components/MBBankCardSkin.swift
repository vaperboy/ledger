import SwiftUI

struct MBBankCardSkin: Equatable, Sendable, Identifiable {
    let id: String
    let title: String
    let rarity: MBRarity
    let art: MBArtKey?
    let tint: Color?

    static let standard = MBBankCardSkin(id: "card.gold", title: "Magnate gold", rarity: .common,
                                         art: ArtAsset.exists(standardArt) ? .file(standardArt) : nil, tint: nil)
    private static let standardArt = "artifact.card.gold"
}
