import SwiftUI
import GameCore
import Simulation

struct CollectionCard: View {
    @ObservedObject private var season = SeasonModel.shared
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    var summary: CabinetSummary.CollectionSummary
    @State private var thumbFrame: CGRect = .zero
    @State private var lifted = false
    @State private var flash: Color?
    @State private var claimedNow = false

    private var claimed: Bool { summary.claimed || claimedNow }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBPictureBand(art: .file(summary.picture), kind: "Collection", height: 84)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(summary.name).mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBRingGauge(value: Double(summary.have) / Double(max(1, summary.total)), label: "Collection", tone: summary.done ? .gain : .brass, size: .s28)
                    Text("\(summary.have) of \(summary.total)").mbText(.caption, color: summary.done ? MB.gain : MB.inkSoft).monospacedDigit()
                }
                if !summary.blurb.isEmpty {
                    Text(summary.blurb).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: 4), spacing: MB.Space.m) {
                    ForEach(summary.members) { (m: CabinetSummary.MemberNiche) in
                        NicheCell(picture: m.owned ? (m.item.map { NicheCell.Picture.piece($0) } ?? .outline(m.def)) : .outline(m.def),
                                  name: m.def?.name ?? "", plate: m.item.map { ArtifactCatalog.label($0) } ?? "",
                                  rarity: m.def.map { MBRarity($0.rarity) }, locked: !m.owned)
                    }
                }
                rewardLine
            }
        }
        .mbCard()
        .mbEdgeFlash(flash, radius: MB.Radius.card)
        .accessibilityElement(children: .contain)
        .task(id: summary.done && !claimed) {
            guard summary.done, !claimed else { return }
            flash = MB.brassHi
        }
    }

    @ViewBuilder private var rewardLine: some View {
        if let title = summary.rewardTitle, let reward = GoldCosmetics.cosmetic(summary.rewardID) {
            HStack(spacing: MB.Space.s) {
                RewardThumb(item: Unlockable(reward), size: 44, opensPreview: false)
                    .offset(y: lifted ? -24 : 0)
                    .scaleEffect(lifted ? 1.15 : 1)
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { thumbFrame = $0 }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Reward").mbText(.caption, color: MB.inkFaint)
                    Text(title).mbText(.body, color: MB.ink).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                if summary.done && claimed {
                    MBStatusPill(text: "Claimed", state: .ok)
                    Button { store.showReward(Unlockable(reward), links: true, lock: nil) } label: { Text("Use now").mbText(.caption, color: MB.brass).frame(minHeight: MB.Space.touch) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("collection-use-" + summary.id)
                }
            }
            .animation(MBMotion.fade, value: claimed)
            if summary.done && !claimed {
                Button { claim(reward) } label: { Text("Claim reward").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("collection-claim-" + summary.id)
            }
        } else {
            Text("Progress only: this collection has no reward.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private func claim(_ reward: GoldCosmetic) {
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
        season.grantOwned(summary.rewardID)
        let from: CGRect = thumbFrame
        if motion.reduceMotion {
            claimedNow = true
            return
        }
        withAnimation(MBMotion.reward) { lifted = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            MBRewardFlight.shared.send(Unlockable(reward), from: from, to: .storeTab)
            withAnimation(MBMotion.zoom) { lifted = false }
            try? await Task.sleep(for: .milliseconds(420))
            claimedNow = true
        }
    }
}
