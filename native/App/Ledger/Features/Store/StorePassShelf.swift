import SwiftUI
import Simulation

private struct StoreStep: Identifiable {
    var tier: Int
    var reward: SeasonReward
    var id: Int { tier }
}

struct StorePassShelf: View {
    var offer: OfferSummary
    var openPass: () -> Void
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        if offer.kind != .none {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                StoreShelfTitle(title: offer.title)
                Text(offer.fact).storeText(.body, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
                if offer.kind == .passOpen { progress }
                nextRewards
                if offer.kind == .pass { buyButtons }
                Button(offer.ready > 0 ? (offer.ready == 1 ? "1 reward ready" : "\(offer.ready) rewards ready") : "See every reward") { MBHaptics.play(.tick); openPass() }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true, fill: MBStoreTone.navy.opacity(0.5)))
                    .accessibilityIdentifier("store-open-pass")
            }
            .padding(MBStoreTone.side)
            .background(LinearGradient(colors: [MBStoreTone.passStart, MBStoreTone.passEnd], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    private var progress: some View {
        GeometryReader { (g: GeometryProxy) in
            ZStack(alignment: .leading) {
                Capsule().fill(MBStoreTone.ink.opacity(0.2))
                Capsule().fill(MBStoreTone.gold).frame(width: g.size.width * CGFloat(offer.progress))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private var upcoming: [StoreStep] {
        let pass: SeasonPass = season.pass
        var out: [StoreStep] = []
        var tier: Int = pass.tier + 1
        while out.count < 4 && tier <= SeasonPass.tierCount {
            if let r = pass.reward(.premium, tier: tier) ?? pass.reward(.free, tier: tier) { out.append(StoreStep(tier: tier, reward: r)) }
            tier += 1
        }
        return out
    }

    @ViewBuilder private var nextRewards: some View {
        let next: [StoreStep] = upcoming
        if !next.isEmpty {
            HStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(next) { (step: StoreStep) in
                    VStack(spacing: MB.Space.snug) {
                        RewardThumb(item: .reward(step.reward, step.reward.rarity), size: 60, opensPreview: false)
                            .frame(maxWidth: .infinity, minHeight: 66)
                            .storeTile(fill: MBStoreTone.ink.opacity(0.12), radius: MBStoreTone.tileRadius)
                        Text("Step \(step.tier)").storeText(.note)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("store-next-rewards")
        }
    }

    private var buyButtons: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            buy(.seasonBundle, title: "Pass", bundle: GoldStore.seasonBundle, identifier: "plan-season-bundle")
            buy(.seasonLevels, title: "Pass and \(GoldStore.seasonLevels.tiers) steps at once", bundle: GoldStore.seasonLevels, identifier: "plan-season-levels")
        }
    }

    private func buy(_ item: PurchaseItem, title: String, bundle: SeasonBundle, identifier: String) -> some View {
        let price: String = purchases.price(item) ?? (purchases.catalogLoaded ? "Unavailable" : "\u{2026}")
        let gold: String = bundle.gold > 0 ? " and " + StoreText.gold(bundle.gold) : ""
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button { MBHaptics.play(.tick); purchases.request(item) } label: { Text(title + ", " + price) }
                .buttonStyle(MBStoreQuietButtonStyle(wide: true, fill: MBStoreTone.ink, ink: MBStoreTone.passStart))
                .disabled(purchases.isBusy || purchases.price(item) == nil)
                .accessibilityIdentifier(identifier)
            Text("Premium rewards, " + StorePurchase.boxText(bundle) + gold + ". One season, nothing renews.")
                .storeText(.note, MBStoreTone.soft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StoreBoxesShelf: View {
    var title: String
    var kinds: [BoxKind]
    var note: String = ""
    var see: (BoxKind) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreShelfTitle(title: title)
            if !note.isEmpty { Text(note).storeText(.body, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MBStoreTone.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 3), spacing: MBStoreTone.gap) {
                ForEach(kinds, id: \.self) { (kind: BoxKind) in tile(kind) }
            }
        }
    }

    private func tile(_ kind: BoxKind) -> some View {
        Button { MBHaptics.play(.tick); see(kind) } label: {
            VStack(spacing: MB.Space.xs) {
                BoxPicture(kind: kind, size: 70)
                Text(kind.title).storeText(.note).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
                HStack(spacing: MB.Space.xs) {
                    MBCoin(size: 16)
                    Text(kind.price.formatted()).storeText(.name, MBStoreTone.gold).monospacedDigit()
                }
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity)
            .storeTile()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title + ", " + StoreText.gold(kind.price))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-box-" + kind.rawValue)
    }
}
