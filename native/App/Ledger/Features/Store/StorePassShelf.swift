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
            VStack(alignment: .leading, spacing: MB.Space.s) {
                header
                Text(offer.fact).storeText(.body, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
                if offer.kind == .passOpen { progress }
                nextRewards
                if offer.kind == .pass { buyTerms }
                Button(offer.ready > 0 ? (offer.ready == 1 ? "1 reward ready" : "\(offer.ready) rewards ready") : "See every reward") { MBHaptics.play(.tick); openPass() }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true, height: MB.Space.touch, fill: MBStoreTone.navy.opacity(0.5)))
                    .accessibilityIdentifier("store-open-pass")
            }
            .padding(.horizontal, MBStoreTone.side)
            .padding(.vertical, MB.Space.l)
            .background(LinearGradient(colors: [MBStoreTone.passStart, MBStoreTone.passEnd], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { title; Spacer(minLength: MB.Space.s); pricePill }
            VStack(alignment: .leading, spacing: MB.Space.xs) { title; pricePill }
        }
    }

    private var title: some View {
        Text(offer.title).storeText(.section)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func priceText(_ item: PurchaseItem) -> String {
        purchases.price(item) ?? (purchases.catalogLoaded ? "Unavailable" : "\u{2026}")
    }

    @ViewBuilder private var pricePill: some View {
        if offer.kind == .pass {
            Button { MBHaptics.play(.tick); purchases.request(.seasonBundle) } label: { Text(priceText(.seasonBundle)).fixedSize() }
                .buttonStyle(MBStoreQuietButtonStyle(height: MB.Space.touch, fill: MBStoreTone.ink, ink: MBStoreTone.passStart))
                .disabled(purchases.isBusy || purchases.price(.seasonBundle) == nil)
                .accessibilityLabel("Buy the pass for " + priceText(.seasonBundle))
                .accessibilityIdentifier("plan-season-bundle")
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
                ForEach(next) { (step: StoreStep) in stepTile(step, first: step.tier == next.first?.tier) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("store-next-rewards")
        }
    }

    private func stepTile(_ step: StoreStep, first: Bool) -> some View {
        VStack(spacing: MB.Space.xs) {
            RewardThumb(item: .reward(step.reward, step.reward.rarity), size: 58, opensPreview: false)
                .frame(maxWidth: .infinity, minHeight: 66)
                .storeTile(fill: MBStoreTone.ink.opacity(0.12), edge: first ? MBStoreTone.gold : nil, radius: MBStoreTone.tileRadius)
            Text("Step \(step.tier)").storeText(.note)
        }
        .frame(maxWidth: .infinity)
    }

    private var buyTerms: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            terms(GoldStore.seasonBundle)
            Button { MBHaptics.play(.tick); purchases.request(.seasonLevels) } label: {
                Text("Pass and \(GoldStore.seasonLevels.tiers) steps at once, " + priceText(.seasonLevels))
            }
            .buttonStyle(MBStoreQuietButtonStyle(wide: true, height: MB.Space.touch, fill: MBStoreTone.ink, ink: MBStoreTone.passStart))
            .disabled(purchases.isBusy || purchases.price(.seasonLevels) == nil)
            .accessibilityIdentifier("plan-season-levels")
            if Self.termsLine(GoldStore.seasonLevels) != Self.termsLine(GoldStore.seasonBundle) { terms(GoldStore.seasonLevels) }
        }
    }

    static func termsLine(_ bundle: SeasonBundle) -> String {
        let gold: String = bundle.gold > 0 ? " and " + StoreText.gold(bundle.gold) : ""
        return "Premium rewards, " + StorePurchase.boxText(bundle) + gold + ". One season, nothing renews."
    }

    private func terms(_ bundle: SeasonBundle) -> some View {
        Text(Self.termsLine(bundle))
            .storeText(.note, MBStoreTone.soft)
            .fixedSize(horizontal: false, vertical: true)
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
                BoxPicture(kind: kind, size: 56)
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
