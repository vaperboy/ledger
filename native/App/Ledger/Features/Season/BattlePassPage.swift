import SwiftUI
import GameCore
import Simulation

struct BattlePassPage: View {
    private enum Tab: String, CaseIterable, Hashable {
        case track = "Track", collection = "Collection"
    }

    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var model = SeasonModel.shared
    @State private var pending: PendingAction?
    @State private var tab: Tab = .track
    @State private var summary: SeasonSummary?
    @State private var focus: Int?
    @State private var claiming = false
    @State private var moment: ClaimMomentContent?
    @State private var showOdds = false

    private var premium: Bool { model.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder) }
    private var premiumWaiting: Bool { model.premiumWaiting(plus: ent.isPlus, founder: ent.isFounder) }
    private var buildKey: SeasonBuildKey { SeasonBuildKey(pass: model.pass, premium: premium, settled: model.settledNote) }

    private var tint: Color { SeasonColor.of(model.pass.seasonNumber) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s = summary {
                hero(s)
                nextCard(s)
                MBSegmented(selection: $tab, items: Tab.allCases, title: { (t: Tab) -> String in t.rawValue }, style: .tabs, label: "Season sections", identifier: { (t: Tab) -> String in "season-tab-\(t.rawValue)" })
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    switch tab {
                    case .track:
                        MBSeasonTrack(summary: s, tint: tint, onClaim: claim, onPreview: preview, focus: $focus)
                        if let b = s.bonus { bonusTrack(b) }
                        if hasBoxRewards(s) { oddsButton }
                    case .collection:
                        collection(s)
                    }
                }
                .transition(.opacity)
                .id(tab)
                .animation(MBMotion.fade, value: tab)
                if premiumWaiting { premiumNote } else if !premium, s.daysLeft > 0 { premiumBlock }
            }
        }
        .overlay {
            if let m = moment {
                ClaimMoment(content: m, tint: tint, done: { withAnimation(MBMotion.exit) { moment = nil } })
                    .id(m.id)
                    .containerRelativeFrame([.horizontal, .vertical])
                    .transition(.opacity)
            }
        }
        .mbSheet(isPresented: $showOdds, title: "Box odds", detent: .full) { LootBoxInfoSheet(kind: .free) }
        .mbConfirm($pending)
        .mbSheet(isPresented: $claiming, title: claimTitle, detent: .fit, paper: true) {
            SeasonClaimSheet(rows: summary.map(SeasonClaimRow.ready) ?? [], onClaim: claimAll)
        }
        .onChange(of: model.refusal) { _, r in
            guard let r else { return }
            MBHaptics.play(.refuse)
            post(r.text, tone: .warn, link: nil)
        }
        .task(id: buildKey) {
            model.refreshSeason()
            let first: Bool = summary == nil
            let s: SeasonSummary = SeasonSummary.make(pass: model.pass, premium: premium, today: model.today, settled: model.settledNote)
            withAnimation(MBMotion.enter) { summary = s }
            if first {
                let waiting: Int? = s.nodes.first { $0.free?.state == .ready || $0.premium?.state == .ready }?.id
                focus = waiting ?? min(s.tierCount, max(1, s.tier))
            }
        }
    }

    private func hero(_ s: SeasonSummary) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Spacer(minLength: 56)
            Text(s.name).mbText(.cardTitle, color: .white).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Tier \(s.tier)").mbText(.bigFigure, color: .white).monospacedDigit().contentTransition(.numericText())
                Text("of \(s.tierCount)").mbText(.caption, color: .white.opacity(0.85))
                Spacer(minLength: MB.Space.s)
                Text(s.daysLeft == 1 ? "1 day left" : "\(s.daysLeft) days left").mbText(.caption, color: .white.opacity(0.85)).monospacedDigit()
            }
            MBProgressBar(fraction: min(1, s.markerPosition / Double(max(1, s.tierCount))), tint: SeasonColor.gold, height: 8)
            Text(s.tier >= s.tierCount ? "Every tier reached" : "\(s.xpPerTier - s.xpIntoTier) XP to tier \(s.tier + 1)")
                .mbText(.caption, color: .white.opacity(0.85))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(MBMotion.roll, value: s.xpIntoTier)
            if let ending = s.ending { MBStatusPill(text: ending, state: .tight, overPicture: true) }
            else if let settled = s.settled { MBStatusPill(text: settled, state: .live, overPicture: true) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                tint
                MBArt(.file("offer.battlepass"), contentMode: .fill).accessibilityHidden(true)
                LinearGradient(colors: [tint.opacity(0.25), tint.opacity(0.92)], startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(shape)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("season-hero")
    }

    private func upcoming(_ s: SeasonSummary) -> (tier: Int, reward: NodeReward, premium: Bool)? {
        for n in s.nodes where n.id > s.tier {
            if premium, let p = n.premium { return (n.id, p, true) }
            if let f = n.free { return (n.id, f, false) }
            if let p = n.premium { return (n.id, p, true) }
        }
        return nil
    }

    private func readyReward(_ s: SeasonSummary) -> NodeReward? {
        for n in s.nodes {
            if let p = n.premium, p.state == .ready { return p }
            if let f = n.free, f.state == .ready { return f }
        }
        return nil
    }

    @ViewBuilder private func nextCard(_ s: SeasonSummary) -> some View {
        let next = upcoming(s)
        if let shown = readyReward(s) ?? next?.reward {
            VStack(spacing: MB.Space.s) {
                Text(s.ready > 0 ? (s.ready == 1 ? "1 REWARD READY" : "\(s.ready) REWARDS READY") : "NEXT REWARD")
                    .mbText(.overline, color: MB.brassHi)
                Button { preview(shown.item, nil) } label: {
                    ZStack {
                        Circle().fill(RadialGradient(colors: [MB.brassHi.opacity(0.5), tint.opacity(0.35), .clear], center: .center, startRadius: 6, endRadius: 100))
                            .frame(width: 196, height: 196)
                        if let skin = shown.skin { SkinFace(item: skin, width: 140) }
                        else { RewardPicture(item: shown.item, size: 140) }
                    }
                    .contentShape(Circle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(shown.title)
                .accessibilityHint("Shows what it is")
                Text(shown.title).mbText(.name).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if s.ready > 0 {
                    Button("Claim all \(s.ready)") { claiming = true }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("season-claim-all")
                } else if let next {
                    Text("Tier \(next.tier)\(next.premium ? " premium" : "") \u{00B7} \((next.tier - s.tier) * s.xpPerTier - s.xpIntoTier) XP to go")
                        .mbText(.caption, color: MB.inkSoft).monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard()
            .animation(MBMotion.enter, value: s.ready)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("season-next")
        }
    }

    private func hasBoxRewards(_ s: SeasonSummary) -> Bool {
        s.nodes.contains { (n: TierNode) -> Bool in
            [n.free, n.premium].contains { (r: NodeReward?) -> Bool in
                if case .reward(let item, _)? = r?.item { return item.kind == .box }
                return false
            }
        }
    }

    private var oddsButton: some View {
        Button("Box odds") { showOdds = true }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .frame(minHeight: MB.Space.touch)
            .accessibilityIdentifier("season-box-odds")
    }

    private func bonusTrack(_ b: BonusTrackSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Bonus track").mbText(.cardTitle)
                    Text(b.reached == 1 ? "1 bonus reached" : "\(b.reached) bonuses reached")
                        .mbText(.caption, color: MB.inkSoft)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("season-bonus-count")
                }
                Spacer(minLength: MB.Space.s)
                if b.ready > 0 {
                    Button("Claim (\(b.ready))") { claimBonus() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .fixedSize()
                        .accessibilityIdentifier("season-bonus-claim")
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            MBProgressBar(fraction: b.progress, tint: MB.brass, height: 4)
            Text("\(b.xpIntoStep) / \(b.xpPerStep) XP to the next bonus: \(b.next)")
                .mbText(.caption, color: MB.inkSoft)
                .contentTransition(.numericText())
            if b.ready > 0 { MBStatusPill(text: "Ready: " + b.prize, state: .ok) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .animation(MBMotion.enter, value: b.ready)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("season-bonus-track")
    }

    private func claimBonus() {
        guard let prize = model.claimBonus(premium: premium) else { refuse(); return }
        rebuildNow()
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
        post("Bonus claimed: " + BonusTrackSummary.text(prize) + ".", tone: .good, link: nil)
    }

    private var claimTitle: String {
        let n: Int = summary?.ready ?? 0
        return n == 1 ? "Claim 1 reward" : "Claim \(n) rewards"
    }

    private var premiumNote: some View {
        Text("Your Plus is still being added to your account. Premium rewards open as soon as it is.")
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("season-premium-waiting")
    }

    private var premiumBlock: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(PlanPerks.premiumUnlockLine(season: model.pass.seasonNumber, ownsPro: ent.ownsPro))
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("season-premium-how")
            buy(.seasonBundle, label: "Unlock premium", primary: true, identifier: "unlock-battle-pass")
            terms(GoldStore.seasonBundle)
            buy(.seasonLevels, label: "Pass and \(GoldStore.seasonLevels.tiers) tiers at once", primary: false, identifier: "season-buy-levels")
            terms(GoldStore.seasonLevels)
            Button("Other ways in the Store", action: openStoreOffer)
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(minHeight: MB.Space.touch)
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
        store.selectTab(.custom)
        StoreFocus.shared.target = "store-offer"
    }

    @ViewBuilder private func collection(_ s: SeasonSummary) -> some View {
        if s.collection.isEmpty {
            MBEmptyState(drawing: .emptySeason, title: "Rewards you claim from the pass stand here.")
                .frame(maxWidth: .infinity)
                .mbCard()
                .accessibilityIdentifier("empty-season")
        } else {
            VStack(spacing: 0) {
                ForEach(s.collection) { r in
                    let on: Bool = model.pass.equipped[r.kind.rawValue] == r.id
                    MBRow(title: r.title, subtitle: r.kindLabel + ". " + r.detail, leading: {
                        RewardThumb(item: Unlockable(r), size: 36)
                    }, trailing: {
                        if on {
                            MBStatusPill(text: "In use", state: .ok)
                        } else if r.kind.isEquippable {
                            MBChip(title: "Use") { _ = model.equip(r.id) }
                        }
                    })
                }
            }
            .mbCard()
        }
    }

    private func preview(_ item: Unlockable, _ lock: String?) {
        store.showReward(item, links: true, lock: lock)
    }

    private func claim(_ tier: Int, _ track: SeasonPass.Track) {
        switch model.claim(track, tier: tier, isPlus: premium) {
        case .claimed(let r):
            rebuildNow()
            store.payOwedXP()
            celebrate(r, more: 0)
            if let line = wearLine(r) { post(line, tone: .good, link: .customise) }
        case .noReward:
            refuse()
        default:
            break
        }
    }

    private func claimAll() {
        let got: [SeasonReward] = model.claimAll(isPlus: premium)
        guard !got.isEmpty else { refuse(); return }
        rebuildNow()
        store.payOwedXP()
        celebrate(got[0], more: got.count - 1)
        let worn: [SeasonReward] = got.filter { (r: SeasonReward) -> Bool in wearLine(r) != nil }
        if worn.count == 1, let line = wearLine(worn[0]) { post(line, tone: .good, link: .customise) }
        else if worn.count > 1 { post("\(worn.count) new items are in your wardrobe.", tone: .good, link: .customise) }
    }

    private func celebrate(_ r: SeasonReward, more: Int) {
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
        withAnimation(MBMotion.enter) { moment = ClaimMomentContent(item: Unlockable(r), title: r.title, more: more) }
    }

    private func rebuildNow() {
        let s: SeasonSummary = SeasonSummary.make(pass: model.pass, premium: premium, today: model.today, settled: model.settledNote)
        withAnimation(MBMotion.reward) { summary = s }
    }

    private func wearLine(_ r: SeasonReward) -> String? {
        switch r.kind {
        case .outfit, .face, .hair, .skin, .bankCard, .screenBackground: return "\(r.title) is in your wardrobe."
        default: return nil
        }
    }

    private func refuse() {
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
        post(StoreSession.shared.canSpend ? "Nothing to claim here yet." : "Claims need a connection. Try again when you are online.", tone: .warn, link: nil)
    }

    private func post(_ title: String, tone: MBEvent.Tone, link: NavRoute?) {
        store.events.post(MBEvent(level: .toast, family: .reward, title: title, text: "", feel: nil, sound: nil, link: link, tone: tone))
    }
}

private struct SeasonBuildKey: Equatable {
    let pass: SeasonPass
    let premium: Bool
    let settled: String?
}
