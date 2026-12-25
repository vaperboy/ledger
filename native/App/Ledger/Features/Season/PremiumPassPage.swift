import SwiftUI
import GameCore
import Simulation

struct PassPiece: Identifiable {
    let id: String
    let tier: Int
    let reward: NodeReward

    static func unlockedNow(_ s: SeasonSummary) -> [PassPiece] {
        s.nodes.compactMap { (n: TierNode) -> PassPiece? in
            guard n.id <= s.tier, let p = n.premium, p.state != .claimed else { return nil }
            return PassPiece(id: "premium-\(n.id)", tier: n.id, reward: p)
        }
    }

    static func premiumAhead(_ s: SeasonSummary, count: Int) -> [PassPiece] {
        Array(s.nodes.compactMap { (n: TierNode) -> PassPiece? in
            guard n.id > s.tier, let p = n.premium else { return nil }
            return PassPiece(id: "ahead-\(n.id)", tier: n.id, reward: p)
        }.prefix(count))
    }

    static func withTiers(_ s: SeasonSummary, count: Int) -> [PassPiece] {
        s.nodes.filter { (n: TierNode) -> Bool in n.id > s.tier && n.id <= s.tier + count }.flatMap { (n: TierNode) -> [PassPiece] in
            var out: [PassPiece] = []
            if let p = n.premium { out.append(PassPiece(id: "boost-premium-\(n.id)", tier: n.id, reward: p)) }
            if let f = n.free { out.append(PassPiece(id: "boost-free-\(n.id)", tier: n.id, reward: f)) }
            return out
        }
    }
}

struct PremiumPassPage: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var model = SeasonModel.shared

    private var premium: Bool { model.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder) }
    private var waiting: Bool { model.premiumWaiting(plus: ent.isPlus, founder: ent.isFounder) }

    var body: some View {
        let s: SeasonSummary = SeasonSummary.make(pass: model.pass, premium: premium, today: model.today, settled: nil)
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                prize(s)
                unlocked(s)
                if waiting { waitingNote }
                else if premium { owned }
                else if s.daysLeft > 0 { offer(s) }
            }
            .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.m).padding(.bottom, MB.Space.xxl)
            .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("premium-pass-page")
        .mbScreen(title: "Premium pass")
    }

    @ViewBuilder private func prize(_ s: SeasonSummary) -> some View {
        if let last = s.nodes.last, let reward = last.premium ?? last.free {
            VStack(spacing: MB.Space.s) {
                Text("THE PRIZE AT TIER \(last.id)").mbText(.overline, color: MB.brassHi)
                Button { store.showReward(reward.item, links: true, lock: "Reach tier \(last.id)") } label: {
                    PrizeStage(item: reward.item, skin: reward.skin, size: 184).contentShape(Circle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(reward.title)
                .accessibilityHint("Shows what it is")
                Text(reward.title).mbText(.cardTitle).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text(s.name).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func unlocked(_ s: SeasonSummary) -> some View {
        let now: [PassPiece] = PassPiece.unlockedNow(s)
        if now.isEmpty {
            shelf("Coming up on premium", PassPiece.premiumAhead(s, count: 6))
        } else {
            shelf(premium ? "Waiting for you" : "Yours right now \u{00B7} \(now.count)", now)
        }
    }

    @ViewBuilder private func shelf(_ title: String, _ pieces: [PassPiece]) -> some View {
        if !pieces.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(title).mbText(.cardTitle).monospacedDigit().accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: MB.Space.s, alignment: .top)], spacing: MB.Space.m) {
                    ForEach(Array(pieces.enumerated()), id: \.element.id) { (i: Int, p: PassPiece) in
                        Button { store.showReward(p.reward.item, links: true, lock: "Needs the premium track") } label: {
                            VStack(spacing: MB.Space.xxs) {
                                RewardFace(item: p.reward.item, skin: p.reward.skin, size: 72)
                                Text(p.reward.title).mbText(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                Text("Tier \(p.tier)").mbText(.caption, color: MB.inkSoft).monospacedDigit()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(MBPressStyle())
                        .mbStagger(i)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private var waitingNote: some View {
        Text("Your Plus is still being added to your account. Premium rewards open as soon as it is.")
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }

    private var owned: some View {
        MBStatusPill(text: "Premium is yours", state: .ok)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func offer(_ s: SeasonSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(PlanPerks.premiumUnlockLine(season: model.pass.seasonNumber, ownsPro: ent.ownsPro))
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("season-premium-how")
            buy(.seasonBundle, label: "Unlock premium", primary: true, identifier: "unlock-battle-pass-buy")
            terms(GoldStore.seasonBundle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        shelf("With \(GoldStore.seasonLevels.tiers) tiers at once", PassPiece.withTiers(s, count: GoldStore.seasonLevels.tiers))
        VStack(alignment: .leading, spacing: MB.Space.m) {
            buy(.seasonLevels, label: "Pass and \(GoldStore.seasonLevels.tiers) tiers at once", primary: false, identifier: "season-buy-levels")
            terms(GoldStore.seasonLevels)
            Button("Other ways in the Store", action: openStoreOffer)
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("season-other-ways")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func buy(_ item: PurchaseItem, label: String, primary: Bool, identifier: String) -> some View {
        let price: String = purchases.price(item) ?? (purchases.catalogLoaded ? "Unavailable" : "\u{2026}")
        let button = Button(label + " \u{00B7} " + price) { MBHaptics.play(.tick); purchases.request(item) }
            .disabled(purchases.isBusy || purchases.price(item) == nil)
            .accessibilityIdentifier(identifier)
        if primary { button.buttonStyle(MBPrimaryButtonStyle(size: .large)) }
        else { button.buttonStyle(MBSecondaryButtonStyle(size: .large)) }
    }

    private func terms(_ bundle: SeasonBundle) -> some View {
        Text(StorePassShelf.termsLine(bundle))
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func openStoreOffer() {
        StoreFocus.shared.target = "store-offer"
        store.openStore()
    }
}
