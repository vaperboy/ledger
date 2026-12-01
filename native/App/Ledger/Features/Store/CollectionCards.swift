import SwiftUI
import GameCore
import Simulation

/// One card per collection: pieces owned of total, the reward, and a claim button once it is complete.
struct CollectionCard: View {
    @Environment(\.outsidePalette) private var P
    @ObservedObject private var season = SeasonModel.shared
    @EnvironmentObject var store: GameStore
    var collection: ArtifactCollection
    var cabinet: Cabinet

    var body: some View {
        let p: (have: Int, total: Int) = cabinet.progress(collection)
        let done: Bool = cabinet.isComplete(collection)
        let reward: GoldCosmetic? = GoldCosmetics.cosmetic(collection.rewardID)
        let claimed: Bool = season.pass.owned.contains(collection.rewardID)
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            OfferPicture(name: "collection." + collection.id)
            HStack(alignment: .firstTextBaseline) {
                Text(collection.name.tidyText).textStyle(.headline)
                Spacer(minLength: Theme.Space.s)
                Text("\(p.have) of \(p.total)").textStyle(.caption, tint: done ? P.gain : P.inkSoft, numeric: true)
            }
            if !collection.blurb.isEmpty { Text(collection.blurb.tidyText).textStyle(.caption).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: Theme.Space.s) {
                ForEach(collection.members, id: \.self) { (id: String) in
                    if let def = ArtifactCatalog.def(id) { RewardThumb(item: .pieceDef(def), size: 44, dimmed: !cabinet.owns(id)) }
                }
            }
            ProgressView(value: Double(p.have), total: Double(max(1, p.total))).tint(done ? P.gain : P.accent)
            rewardLine(reward, done: done, claimed: claimed)
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(P.inset))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func rewardLine(_ reward: GoldCosmetic?, done: Bool, claimed: Bool) -> some View {
        if let reward {
            HStack(spacing: Theme.Space.s) {
                RewardThumb(item: Unlockable(reward), size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Reward").textStyle(.caption, tint: P.inkFaint)
                    Text(reward.item.title.tidyText).textStyle(.body, weight: .medium).lineLimit(2)
                }
                Spacer(minLength: Theme.Space.s)
                if done && claimed {
                    Text("Claimed").textStyle(.caption, tint: P.gain, weight: .semibold)
                }
            }
            if done && !claimed {
                Button { MBHaptics.play(.rewardRise); season.grantOwned(collection.rewardID); store.showRewards("Reward claimed", [Unlockable(reward)]) } label: { Text("Claim reward") }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .accessibilityIdentifier("collection-claim-" + collection.id)
            }
        } else {
            Text("Progress only: this collection has no reward.").textStyle(.caption, tint: P.inkFaint)
        }
    }
}
