import SwiftUI
import Simulation

struct StoreStep: Identifiable {
    var tier: Int
    var reward: SeasonReward
    var id: Int { tier }

    static func upcoming(_ pass: SeasonPass, most: Int = 4) -> [StoreStep] {
        var out: [StoreStep] = []
        var tier: Int = pass.tier + 1
        while out.count < most && tier <= SeasonPass.tierCount {
            if let r = pass.reward(.premium, tier: tier) ?? pass.reward(.free, tier: tier) { out.append(StoreStep(tier: tier, reward: r)) }
            tier += 1
        }
        return out
    }
}

struct StorePassShelf: View {
    var offer: OfferSummary
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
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
                if offer.kind == .passOpen {
                    progress
                    standing
                } else {
                    opening
                    buyTerms
                }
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
            Button { show(prize.reward, lock: "Reach step \(prize.tier)") } label: {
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
            .accessibilityHint("Shows what it is")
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

    @ViewBuilder private var pricePill: some View {
        if offer.kind == .pass {
            Button { MBHaptics.play(.tick); purchases.request(.seasonBundle) } label: { Text(purchases.priceText(.seasonBundle)).fixedSize() }
                .buttonStyle(MBStoreQuietButtonStyle(height: MB.Space.touch, fill: MBStoreTone.ink, ink: MBStoreTone.passStart))
                .disabled(purchases.isBusy || purchases.price(.seasonBundle) == nil)
                .accessibilityLabel("Buy the pass for " + purchases.priceText(.seasonBundle))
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

    @ViewBuilder private var nextRewards: some View {
        let next: [StoreStep] = StoreStep.upcoming(season.pass)
        if !next.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : next.count), spacing: MB.Space.s) {
                ForEach(next) { (step: StoreStep) in stepTile(step, first: step.tier == next.first?.tier) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-next-rewards")
        }
    }

    static func stepWords(_ tier: Int, premium: Bool) -> String {
        "Step \(tier) \u{00B7} " + (premium ? "Premium" : "Free")
    }

    private func stepTile(_ step: StoreStep, first: Bool) -> some View {
        Button { show(step.reward, lock: "Reach step \(step.tier)") } label: {
            VStack(spacing: MB.Space.xs) {
                RewardThumb(item: .reward(step.reward, step.reward.rarity), size: 68, opensPreview: false)
                    .frame(maxWidth: .infinity, minHeight: 80)
                    .storeTile(fill: MBStoreTone.ink.opacity(0.12), edge: first ? MBStoreTone.gold : nil, radius: MBStoreTone.tileRadius)
                Text(Self.stepWords(step.tier, premium: step.reward.premium)).storeText(.note).multilineTextAlignment(.center)
                Text(step.reward.title).storeText(.note).multilineTextAlignment(.center).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows what it is")
    }

    private func show(_ reward: SeasonReward, lock: String) {
        MBHaptics.play(.tick)
        store.showReward(Unlockable(reward), links: true, lock: lock)
    }

    private var claimable: Bool { season.premiumClaimable(plus: ent.hasPlusPerks, founder: ent.isFounder) }

    private var summary: SeasonSummary { SeasonSummary.make(pass: season.pass, premium: claimable, today: season.today, settled: nil) }

    @ViewBuilder private var standing: some View {
        gifts(claimable ? "Waiting for you" : "Yours right now")
        if claimable {
            MBStatusPill(text: "Premium is yours", state: .ok)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("store-pass-owned")
        } else {
            Text("Your Plus is still being added to your account. Premium rewards open as soon as it is.")
                .storeText(.note, MBStoreTone.soft)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("store-pass-waiting")
        }
    }

    private func gifts(_ title: String) -> some View {
        let now: [PassPiece] = PassPiece.unlockedNow(summary)
        return StorePassGifts(title: title + " \u{00B7} \(now.count)", pieces: now, identifier: "store-pass-now")
    }

    @ViewBuilder private var opening: some View {
        gifts("Yours right now")
        Text(PlanPerks.premiumUnlockLine(season: season.pass.seasonNumber, ownsPro: ent.ownsPro))
            .storeText(.note, MBStoreTone.soft)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("season-premium-how")
    }

    private var buyTerms: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            terms(GoldStore.seasonBundle)
            StorePassGifts(title: GoldStore.seasonLevels.name, pieces: PassPiece.withTiers(summary, count: GoldStore.seasonLevels.tiers), identifier: "store-pass-steps")
            Button { MBHaptics.play(.tick); purchases.request(.seasonLevels) } label: {
                Text(GoldStore.seasonLevels.name + ", " + purchases.priceText(.seasonLevels))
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

struct StorePassGifts: View {
    var title: String
    var pieces: [PassPiece]
    var identifier: String
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if !pieces.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(title).storeText(.name).monospacedDigit().accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : 4), spacing: MB.Space.s) {
                    ForEach(pieces) { (piece: PassPiece) in tile(piece) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier)
        }
    }

    private func tile(_ piece: PassPiece) -> some View {
        Button { MBHaptics.play(.tick); store.showReward(piece.reward.item, links: true, lock: "Needs the premium track") } label: {
            VStack(spacing: MB.Space.xxs) {
                RewardFace(item: piece.reward.item, skin: piece.reward.skin, size: 60)
                    .frame(maxWidth: .infinity, minHeight: 68)
                    .storeTile(fill: MBStoreTone.ink.opacity(0.12), radius: MBStoreTone.tileRadius)
                Text(piece.reward.title).storeText(.note).multilineTextAlignment(.center).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Text("Step \(piece.tier)").storeText(.note, MBStoreTone.soft).monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows what it is")
    }
}

struct StoreBoxesShelf: View {
    var title: String
    var kinds: [BoxKind]
    var note: String = ""
    var see: (BoxKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !note.isEmpty { Text(note).storeText(.body, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true).padding(.bottom, MB.Space.s) }
            ForEach(kinds, id: \.self) { (kind: BoxKind) in
                row(kind)
                if kind != kinds.last { Rectangle().fill(MBStoreTone.ink.opacity(0.12)).frame(height: 1) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func row(_ kind: BoxKind) -> some View {
        Button { MBHaptics.play(.tick); see(kind) } label: {
            HStack(spacing: MB.Space.m) {
                BoxPicture(kind: kind, size: 56)
                    .mbDrop(0.5, radius: 10, y: 8)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(kind.title).storeText(.name)
                    Text(StoreChances.headline(kind)).storeText(.note, MBStoreTone.soft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBCoin(size: 18)
                Text(kind.price.whole).storeText(.name).monospacedDigit().fixedSize()
            }
            .padding(.vertical, MB.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title + ", " + StoreText.gold(kind.price) + ", " + StoreOdds.line(kind))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-box-" + kind.rawValue)
    }
}
