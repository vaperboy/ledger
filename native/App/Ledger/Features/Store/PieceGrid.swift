import SwiftUI
import Simulation

struct PieceGrid: View {
    var items: [ArtifactItem]
    var idPrefix: String
    var onPick: (ArtifactItem) -> Void

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
            ForEach(items) { (item: ArtifactItem) in tile(item) }
        }
    }

    private func tile(_ item: ArtifactItem) -> some View {
        let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
        let card: CardDef? = CardCatalog.def(forItem: item.id)
        let name: String = card?.name ?? def?.name ?? "Artifact"
        let rarity: MBRarity? = (def?.rarity ?? card?.rarity).map { MBRarity($0) }
        return Button { MBHaptics.play(.tick); onPick(item) } label: {
            NicheCell(picture: card.map { NicheCell.Picture.card($0) } ?? .piece(item), name: name, plate: ArtifactCatalog.label(item), rarity: rarity)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(idPrefix + item.id)
    }
}
