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
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        if offer.kind != .none {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                header
                nextRewards
                grandPrize
                Text(offer.fact).storeText(.body, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
                if offer.kind == .passOpen { progress }
                if offer.kind == .pass { buyTerms }
                Button(offer.ready > 0 ? (offer.ready == 1 ? "1 reward ready" : "\(offer.ready) rewards ready") : "See every reward") { MBHaptics.play(.tick); openPass() }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true, height: MB.Space.touch, fill: MBStoreTone.navy.opacity(0.5)))
                    .accessibilityIdentifier("store-open-pass")
            }
            .padding(.horizontal, MBStoreTone.side)
            .padding(.vertical, MB.Space.l)
            .background {
                ZStack(alignment: .top) {
                    LinearGradient(colors: [MBStoreTone.passStart, MBStoreTone.passEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
                    MBStoreRays(color: MBStoreTone.lookRay, size: 520, strength: 0.35).offset(y: 130)
                }
                .clipped()
            }
        }
    }

    private var lastPrize: StoreStep? {
        let pass: SeasonPass = season.pass
        for tier in stride(from: SeasonPass.tierCount, through: 1, by: -1) where tier > pass.tier {
            if let r = pass.reward(.premium, tier: tier) ?? pass.reward(.free, tier: tier) { return StoreStep(tier: tier, reward: r) }
        }
        return nil
    }

    @ViewBuilder private var grandPrize: some View {
        if let prize = lastPrize {
            let shape = RoundedRectangle(cornerRadius: MBStoreTone.radius, style: .continuous)
            Button { MBHaptics.play(.tick); openPass() } label: {
                ZStack(alignment: .bottomLeading) {
                    RadialGradient(colors: [MBRarity(prize.reward.rarity ?? .legendary).vivid.opacity(0.7), MBStoreTone.navy.opacity(0.4)],
                                   center: .center, startRadius: 0, endRadius: 190)
                    StoreTileArt(reward: prize.reward)
                    LinearGradient(colors: [.clear, MBStoreTone.navy.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(prize.reward.title).storeText(.button)
                        Text(Self.stepWords(prize.tier, premium: prize.reward.premium)).storeText(.note, MBStoreTone.gold)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(MB.Space.m)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 188)
                .clipShape(shape)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .overlay(shape.strokeBorder(MBStoreTone.gold.opacity(0.7), lineWidth: 1))
                .mbSheen(cornerRadius: MBStoreTone.radius)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(prize.reward.title + ", " + Self.stepWords(prize.tier, premium: prize.reward.premium))
            .accessibilityIdentifier("store-pass-prize")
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
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : next.count), spacing: MB.Space.s) {
                ForEach(next) { (step: StoreStep) in stepTile(step, first: step.tier == next.first?.tier) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("store-next-rewards")
        }
    }

    static func stepWords(_ tier: Int, premium: Bool) -> String {
        "Step \(tier) \u{00B7} " + (premium ? "Premium" : "Free")
    }

    private func stepTile(_ step: StoreStep, first: Bool) -> some View {
        VStack(spacing: MB.Space.xs) {
            RewardThumb(item: .reward(step.reward, step.reward.rarity), size: 68, opensPreview: false)
                .frame(maxWidth: .infinity, minHeight: 80)
                .storeTile(fill: MBStoreTone.ink.opacity(0.12), edge: first ? MBStoreTone.gold : nil, radius: MBStoreTone.tileRadius)
            Text(Self.stepWords(step.tier, premium: step.reward.premium)).storeText(.note).multilineTextAlignment(.center)
            Text(step.reward.title).storeText(.note).multilineTextAlignment(.center).lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var buyTerms: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            terms(GoldStore.seasonBundle)
            Button { MBHaptics.play(.tick); purchases.request(.seasonLevels) } label: {
                Text(GoldStore.seasonLevels.name + ", " + priceText(.seasonLevels))
            }
            .buttonStyle(MBStoreQuietButtonStyle(wide: true, height: MB.Space.touch, fill: MBStoreTone.ink, ink: MBStoreTone.passStart))
            .disabled(purchases.isBusy || purchases.price(.seasonLevels) == nil)
            .accessibilityIdentifier("plan-season-levels")
            if Self.termsLine(GoldStore.seasonLevels) != Self.termsLine(GoldStore.seasonBundle) { terms(GoldStore.seasonLevels) }
        }
    }

    static func termsLine(_ bundle: SeasonBundle) -> String {
        let gold: String = bundle.gold > 0 ? " and " + StoreText.gold(bundle.gold) : ""
        let shown: [(kind: BoxKind, count: Int)] = StoreGate.paidBoxesAllowed ? bundle.boxes : []
        let odds: String = shown.map { " " + $0.kind.title + " odds: " + StoreOdds.line($0.kind) + "." }.joined()
        return "Premium rewards, " + StorePurchase.boxText(bundle) + gold + ". One season, nothing renews." + odds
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
                BoxPicture(kind: kind, size: 68)
                    .mbDrop(0.5, radius: 10, y: 8)
                    .frame(maxWidth: .infinity)
                    .background { RadialGradient(colors: [kind.drawingColors.first?.opacity(0.65) ?? MBStoreTone.boxRay.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 48) }
                Text(kind.title).storeText(.note).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
                HStack(spacing: MB.Space.xs) {
                    MBCoin(size: 16)
                    Text(kind.price.formatted()).storeText(.name, MBStoreTone.gold).monospacedDigit()
                }
                StoreOddsLines(kind: kind)
                Spacer(minLength: 0)
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile(fill: MBStoreTone.boxRay.opacity(0.12), edge: MBStoreTone.boxRay.opacity(0.35))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title + ", " + StoreText.gold(kind.price) + ", " + StoreOdds.line(kind))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-box-" + kind.rawValue)
    }
}
