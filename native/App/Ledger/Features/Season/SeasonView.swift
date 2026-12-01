import SwiftUI
import GameCore
import Simulation

struct SeasonView: View {
    private enum Tab: String, CaseIterable, Identifiable {
        case rewards = "Rewards", collection = "Collection"
        var id: String { rawValue }
    }

    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var model = SeasonModel.shared
    @State private var pending: PendingAction?
    @State private var tab: Tab = .rewards
    @Namespace private var tabLine

    private var pass: SeasonPass { model.pass }
    private var premium: Bool { model.premiumOpen(plus: ent.isPlus, founder: ent.isFounder) }
    private var accent: Color { tint(for: "theme") ?? Theme.accent }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summaryCard
                    tabBar
                    content
                        .id(tab)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
                }
                .padding(.horizontal, Theme.Space.margin)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                model.refreshSeason()
                // Land on the first level with a reward to claim, otherwise on the current level.
                let waiting: Int? = (1...SeasonPass.tierCount).first { (t: Int) -> Bool in pass.canClaim(.free, tier: t, isPlus: premium) || pass.canClaim(.premium, tier: t, isPlus: premium) }
                let target: Int = waiting ?? min(SeasonPass.tierCount, max(1, pass.tier))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { withAnimation(.smooth(duration: 0.4)) { proxy.scrollTo("tier\(target)", anchor: .center) } }
            }
        }
        .ledgerBackground()
        .safeAreaInset(edge: .bottom) { if !premium { unlockBar } }
        .mbConfirm($pending)
    }

    private var summaryCard: some View {
        let left: Int = pass.daysLeft(today: model.today)
        let open: Int = pass.claimableCount(isPlus: premium)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Season \(pass.seasonNumber)").capsLabel(accent)
                Spacer(minLength: 8)
                Text(left == 1 ? "Ends tomorrow" : "\(left) days left").textStyle(.caption)
            }
            Text(pass.progressText).textStyle(.headline).fixedSize(horizontal: false, vertical: true)
            ProgressLine(fraction: pass.tierProgress, tint: accent, height: 6)
            if let ending = pass.endingNote(today: model.today, isPlus: premium) {
                Text(ending).textStyle(.caption, tint: Theme.warn).fixedSize(horizontal: false, vertical: true)
            } else if let missed = pass.missedNote, left > SeasonPass.seasonDays - 7 {
                Text(missed).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
            }
            if open > 0 {
                Button { claimAll() } label: {
                    Text(open == 1 ? "Claim 1 reward" : "Claim \(open) rewards")
                        .textStyle(.headline, tint: Theme.accentInk)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(accent))
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: Theme.Radius.hero)
        .animation(.smooth(duration: 0.3), value: open)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases) { t in
                Button {
                    MBHaptics.play(.tick)
                    withAnimation(.smooth(duration: 0.3)) { tab = t }
                } label: {
                    Text(t.rawValue)
                        .textStyle(.body, tint: tab == t ? Theme.accentInk : Theme.inkSoft, weight: .semibold)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if tab == t { Capsule().fill(accent).matchedGeometryEffect(id: "tabPill", in: tabLine) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.inset))
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .rewards: rewardsList
        case .collection: collectionList
        }
    }

    private var unlockBar: some View {
        Button { MBHaptics.play(.tick); store.openApp(.store) } label: {
            HStack(spacing: 8) {
                LedgerGlyph(glyph: Glyph.lock, size: 16, tint: Theme.accentInk)
                Text("Unlock battle pass").textStyle(.headline, tint: Theme.accentInk)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Capsule().fill(accent))
            .padding(.horizontal, Theme.Space.margin)
            .padding(.vertical, 8)
        }
        .buttonStyle(PressableStyle())
        .background(Theme.page.opacity(0.96))
        .accessibilityIdentifier("unlock-battle-pass")
    }

    private var rewardsList: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Free").textStyle(.label, tint: Theme.inkSoft).frame(maxWidth: .infinity)
                Text("").frame(width: 34)
                Text("Premium").textStyle(.label, tint: Theme.inkSoft).frame(maxWidth: .infinity)
            }
            ForEach(1...SeasonPass.tierCount, id: \.self) { t in row(t).id("tier\(t)") }
        }
    }

    private func row(_ t: Int) -> some View {
        let reached: Bool = t <= pass.tier
        return HStack(alignment: .center, spacing: 8) {
            cell(.free, t)
            Text("\(t)")
                .textStyle(.caption, tint: reached ? Theme.accentInk : Theme.inkFaint, numeric: true, weight: .semibold)
                .frame(width: 34, height: 34)
                .background(Circle().fill(reached ? accent : Theme.inset))
            cell(.premium, t)
        }
    }

    @ViewBuilder private func cell(_ track: SeasonPass.Track, _ t: Int) -> some View {
        if let r = pass.reward(track, tier: t) {
            let claimed: Bool = pass.isClaimed(track, tier: t)
            let ready: Bool = pass.canClaim(track, tier: t, isPlus: premium)
            let locked: Bool = track == .premium && !premium
            // The picture opens the preview; the words beside it claim the tier.
            HStack(alignment: .center, spacing: 8) {
                if let skin = MBSkinCatalog.item(r.id) {
                    SkinFace(item: skin, width: 40).opacity(claimed ? 0.5 : 1).frame(width: 44, height: 44)
                } else {
                    RewardThumb(item: Unlockable(r), size: 44, dimmed: claimed, lock: claimed ? nil : lockNote(t, ready: ready, locked: locked))
                }
                Button { tap(track, t) } label: {
                    HStack(alignment: .center, spacing: 4) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).textStyle(.caption, tint: Theme.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            Text(claimed ? "Claimed" : ready ? "Claim" : locked ? "Premium" : "Tier \(t)").textStyle(.label, tint: ready ? accent : Theme.inkFaint)
                        }
                        Spacer(minLength: 0)
                        if claimed { LedgerGlyph(glyph: Glyph.check, size: 12, tint: Theme.gain) }
                        else if locked { LedgerGlyph(glyph: Glyph.lock, size: 12, tint: Theme.inkFaint) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(track == .premium ? "Premium" : "Free") tier \(t): \(r.title). \(claimed ? "Claimed" : ready ? "Ready to claim" : locked ? "Locked, part of the premium track" : "Not reached yet")")
            }
            .padding(6)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(ready ? accent : Theme.line, lineWidth: ready ? 1.5 : 1))
            .opacity(claimed || ready || t <= pass.tier ? 1 : 0.72)
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 1)
        }
    }

    /// An unclaimed tier is only a preview: it says what is still needed, never "Use".
    private func lockNote(_ t: Int, ready: Bool, locked: Bool) -> String {
        if ready { return "Claim this tier in the pass to use it." }
        if t > pass.tier { return "Reach level \(t)" }
        return locked ? "Needs the premium pass" : "Claim this tier in the pass to use it."
    }

    private func tap(_ track: SeasonPass.Track, _ t: Int) {
        if track == .premium && !premium { store.openApp(.store); return }
        guard pass.canClaim(track, tier: t, isPlus: premium) else { return }
        if case .claimed(let r) = model.claim(track, tier: t, isPlus: premium) { announce([r]) }
    }

    private func claimAll() {
        let got: [SeasonReward] = model.claimAll(isPlus: premium)
        if !got.isEmpty { announce(got) }
    }

    /// What was claimed is shown with its picture, what it is, and a way to use it at once.
    private func announce(_ rewards: [SeasonReward]) {
        MBHaptics.play(.rewardRise)
        store.showRewards(rewards.count == 1 ? "Reward claimed" : "\(rewards.count) rewards claimed", rewards.map { (r: SeasonReward) -> Unlockable in Unlockable(r) })
    }

    private var collection: [SeasonReward] { SeasonRewards.all.filter { pass.owned.contains($0.id) && $0.kind != .box && $0.kind != .gold && $0.kind != .profileCard && $0.kind != .companyCard && $0.kind != .artifact && $0.kind != .xp } }

    @ViewBuilder private var collectionList: some View {
        if collection.isEmpty {
            Text("Rewards you claim from the pass appear here.").textStyle(.body, tint: Theme.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(collection) { r in
                    let on: Bool = pass.equipped[r.kind.rawValue] == r.id
                    HStack(alignment: .top, spacing: 10) {
                        RewardThumb(item: Unlockable(r), size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).textStyle(.headline)
                            Text(r.kindLabel + ". " + r.detail).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if r.kind.isEquippable {
                            Button(on ? "In use" : "Use") { model.equipAsking(r.id, pending: $pending) }
                                .textStyle(.body, tint: on ? Theme.inkFaint : accent)
                                .disabled(on)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private func tint(for kind: String) -> Color? {
        guard let id = pass.equipped[kind], let c = SeasonRewards.item(id)?.colors.first else { return nil }
        return Color(hex: c)
    }
}
