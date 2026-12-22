import SwiftUI
import GameCore
import Simulation

struct SeasonTrackSection: View {
    private enum Tab: String, CaseIterable, Hashable {
        case track = "Track", collection = "Collection"
    }

    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var model = SeasonModel.shared
    @State private var pending: PendingAction?
    @State private var tab: Tab = .track
    @State private var summary: SeasonSummary?
    @State private var focus: Int?
    @State private var claiming = false

    private var premium: Bool { model.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder) }
    private var premiumWaiting: Bool { model.premiumWaiting(plus: ent.isPlus, founder: ent.isFounder) }
    private var buildKey: SeasonBuildKey { SeasonBuildKey(pass: model.pass, premium: premium, settled: model.settledNote) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s = summary {
                header(s)
                claimAllButton(s)
                MBSegmented(selection: $tab, items: Tab.allCases, title: { (t: Tab) -> String in t.rawValue }, style: .tabs, label: "Season sections", identifier: { (t: Tab) -> String in "season-tab-\(t.rawValue)" })
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    switch tab {
                    case .track:
                        MBSeasonTrack(summary: s, onClaim: claim, onPreview: preview, focus: $focus)
                        if let b = s.bonus { bonusTrack(b) }
                    case .collection:
                        collection(s)
                    }
                }
                .transition(.opacity)
                .id(tab)
                .animation(MBMotion.fade, value: tab)
                if premiumWaiting { premiumNote } else if !premium { unlockButton(ready: s.ready > 0) }
            }
        }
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

    private func header(_ s: SeasonSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBPictureBand(art: .file("offer.battlepass"), kind: "Season \(s.season)", height: 112)
                .padding(.top, -MB.Space.l)
                .padding(.horizontal, -MB.Space.l)
            Text(s.name).mbText(.cardTitle)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Tier \(s.tier)").mbText(.bigFigure).monospacedDigit().contentTransition(.numericText())
                Text("of \(s.tierCount)").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(s.daysLeft == 1 ? "1 day left" : "\(s.daysLeft) days left").mbText(.caption, color: MB.inkSoft).monospacedDigit()
            }
            MBProgressBar(fraction: Double(s.xpIntoTier) / Double(max(1, s.xpPerTier)), tint: MB.brass, height: 4)
            Text("\(s.xpIntoTier) of \(s.xpPerTier) XP to the next tier")
                .mbText(.caption, color: MB.inkSoft)
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(MBMotion.roll, value: s.xpIntoTier)
            if let ending = s.ending { MBStatusPill(text: ending, state: .tight) }
            else if let settled = s.settled { MBStatusPill(text: settled, state: .live) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("season-hero")
    }

    @ViewBuilder private func claimAllButton(_ s: SeasonSummary) -> some View {
        if s.ready > 0 {
            Button("Claim all \(s.ready)") { claiming = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("season-claim-all")
                .transition(.opacity)
        }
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
        .padding(MB.Space.l)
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
            .padding(MB.Space.l)
            .mbCard()
            .accessibilityIdentifier("season-premium-waiting")
    }

    private func unlockButton(ready: Bool) -> some View {
        VStack(spacing: MB.Space.m) {
            Text(PlanPerks.premiumUnlockLine(season: model.pass.seasonNumber, ownsPro: ent.ownsPro))
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("season-premium-how")
            if ready {
                Button("Unlock the premium track", action: openStoreOffer)
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("unlock-battle-pass")
            } else {
                Button("Unlock the premium track", action: openStoreOffer)
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("unlock-battle-pass")
            }
        }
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
            .padding(.horizontal, MB.Space.l)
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
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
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
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
        let worn: [SeasonReward] = got.filter { (r: SeasonReward) -> Bool in wearLine(r) != nil }
        if worn.count == 1, let line = wearLine(worn[0]) { post(line, tone: .good, link: .customise) }
        else if worn.count > 1 { post("\(worn.count) new items are in your wardrobe.", tone: .good, link: .customise) }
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
