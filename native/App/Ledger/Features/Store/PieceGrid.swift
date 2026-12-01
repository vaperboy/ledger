import SwiftUI
import Simulation

/// A three-column grid of owned artifacts and cards; tapping one hands it to `onPick`.
struct PieceGrid: View {
    var items: [ArtifactItem]
    var idPrefix: String
    var onPick: (ArtifactItem) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s, alignment: .top), count: 3), spacing: Theme.Space.m) {
            ForEach(items) { (item: ArtifactItem) in tile(item) }
        }
    }

    private func tile(_ item: ArtifactItem) -> some View {
        let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
        let card: CardDef? = CardCatalog.def(forItem: item.id)
        let name: String = card?.name ?? def?.name ?? "Artifact"
        return Button { MBHaptics.play(.tick); onPick(item) } label: {
            VStack(spacing: Theme.Space.xs) {
                ZStack {
                    if let card { CardThumb(def: card, width: 84) }
                    else if let def { ItemArt(artifact: def, size: 64) }
                    else { RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).fill(Theme.inset).frame(width: 64, height: 64) }
                }
                .frame(height: 70)
                Text(name).textStyle(.caption, tint: Theme.ink).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Space.s)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(Theme.inset))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityIdentifier(idPrefix + item.id)
    }
}
