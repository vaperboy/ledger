import SwiftUI
import Simulation

struct StoreOddsLines: View {
    var kind: BoxKind

    var body: some View {
        VStack(spacing: 0) {
            ForEach(StoreOdds.shares(kind), id: \.rarity) { (share: (rarity: BoxRarity, percent: Double)) in
                Text(share.rarity.title + " " + StoreOdds.percentText(share.percent))
                    .storeText(.note, MBStoreTone.soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .accessibilityHidden(true)
    }
}
