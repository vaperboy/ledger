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
    @State private var nodeFrames = SeasonNodeFrames()

    private var premium: Bool { model.premiumOpen(plus: ent.isPlus, founder: ent.isFounder) }
    private var buildKey: Int { model.pass.xp &+ model.pass.claimed.count &+ model.pass.season &+ (premium ? 1 : 0) &+ (model.settledNote == nil ? 0 : 2) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s = summary {
                header(s)
                MBSegmented(selection: $tab, items: Tab.allCases, title: { (t: Tab) -> String in t.rawValue }, style: .tabs, label: "Season sections")
                switch tab {
                case .track:
                    MBSeasonTrack(summary: s, onClaim: claim, onPreview: preview, nodeFrames: nodeFrames, focus: $focus)
                case .collection:
                    collection(s)
                }
                if !premium { unlockButton }
            }
        }
        .mbConfirm($pending)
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
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Tier \(s.tier)").mbText(.bigFigure).contentTransition(.numericText())
                Text("of \(s.tierCount)").mbText(.caption, color: MB.inkSoft)
                Text("Season \(s.season) \u{00B7} " + (s.daysLeft == 1 ? "1 day left" : "\(s.daysLeft) days left")).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                Spacer(minLength: MB.Space.s)
                if s.ready > 0 {
                    Button("Claim all (\(s.ready))") { claimAll() }
                        .accessibilityIdentifier("season-claim-all")
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                }
            }
            Text("\(s.xpIntoTier) / \(s.xpPerTier) XP")
                .mbText(.body, color: MB.inkSoft)
                .contentTransition(.numericText())
                .animation(MBMotion.roll, value: s.xpIntoTier)
            if let ending = s.ending { MBStatusPill(text: ending, state: .tight) }
            else if let settled = s.settled { MBStatusPill(text: settled, state: .live) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
        .animation(MBMotion.enter, value: s.ready)
    }

    private var unlockButton: some View {
        Button {
            store.selectTab(.custom)
            StoreFocus.shared.target = "store-offer"
        } label: {
            Text("Unlock the premium track")
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("unlock-battle-pass")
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
                            MBChip(title: "Use") { model.equipAsking(r.id, pending: $pending) }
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

    private func claim(_ tier: Int, _ track: SeasonPass.Track, _ from: CGRect) {
        switch model.claim(track, tier: tier, isPlus: premium) {
        case .claimed(let r):
            store.payOwedXP()
            fly(r, from: from)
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
        store.payOwedXP()
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
        let frames: [String: CGRect] = nodeFrames.frames
        Task { @MainActor in
            for (i, r) in got.enumerated() {
                guard i < 8 else { break }
                if i > 0 { try? await Task.sleep(for: .milliseconds(80)) }
                fly(r, from: frames[SeasonNodeFrames.key(r.premium ? .premium : .free, r.tier)] ?? .zero)
            }
        }
        for r in got { if let line = wearLine(r) { post(line, tone: .good, link: .customise) } }
        if let first = got.first { focus = first.tier }
    }

    private func fly(_ r: SeasonReward, from: CGRect) {
        guard from != .zero else { return }
        let item = Unlockable(r)
        if r.kind == .gold || r.kind == .xp {
            MBRewardFlight.shared.lift(item, from: from)
        } else {
            MBRewardFlight.shared.send(item, from: from, to: .storeTab)
        }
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
        post("Claims need a connection. Try again when you are online.", tone: .warn, link: nil)
    }

    private func post(_ title: String, tone: MBEvent.Tone, link: NavRoute?) {
        store.events.post(MBEvent(level: .toast, family: .reward, title: title, text: "", feel: nil, sound: nil, link: link, tone: tone))
    }
}
