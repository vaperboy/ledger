import SwiftUI
import GameCore
import Simulation

struct BattlePassPage: View {
    let celebrated: (ClaimMomentContent) -> Void
    let upgrade: () -> Void
    let missions: () -> Void

    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var model = SeasonModel.shared
    @State private var summary: SeasonSummary?
    @State private var claiming = false

    private var premium: Bool { model.premiumClaimable(plus: ent.hasPlusPerks, founder: ent.isFounder) }
    private var premiumWaiting: Bool { model.premiumWaiting(plus: ent.hasPlusPerks, founder: ent.isFounder) }
    private var buildKey: SeasonBuildKey { SeasonBuildKey(pass: model.pass, day: model.today, premium: premium, settled: model.settledNote) }
    private var tint: Color { palette.ink(MB.brass, accent) }
    private var playXPToday: Int { store.engine.map { (e: GameEngine) -> Int in PlayerLevel.passPlayXPUsed(e.state) } ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let s = summary {
                header(s)
                if s.lastDays, let ending = s.ending { endingCard(ending, s) }
                else if let settled = s.settled { MBStatusPill(text: settled, state: .live) }
                if lastCall(s) {
                    progress(s)
                    waiting(s)
                } else {
                    if let spot = s.spotlight { spotlight(spot, s) }
                    progress(s)
                    PassRoad(summary: s, open: open, openRules: openRules)
                }
                if let b = s.bonus { bonusTrack(b) }
                actions(s)
                if !s.owned.isEmpty { ownedRow(s) }
                if premiumWaiting { premiumNote }
            }
        }
        .mbSheet(isPresented: $claiming, title: claimTitle, detent: .card) {
            SeasonClaimSheet(rows: summary?.readySlots ?? [], onClaim: claimAll)
        }
        .onChange(of: model.refusal) { _, r in
            guard let r else { return }
            MBHaptics.play(.refuse)
            PassClaiming.post(r.text, tone: .warn, link: nil, store: store)
        }
        .task(id: buildKey) {
            model.refreshSeason()
            if !purchases.catalogLoaded { await purchases.loadProducts() }
            rebuild()
        }
    }

    private func rebuild() {
        let s: SeasonSummary = SeasonSummary.make(pass: model.pass, premium: premium, today: model.today, settled: model.settledNote)
        withAnimation(MBMotion.enter) { summary = s }
    }

    private func lastCall(_ s: SeasonSummary) -> Bool { s.lastDays && s.ready > 0 }

    private func open(_ slot: PassSlot) {
        MBHaptics.play(.tick)
        store.push(.passReward(slot.tier, slot.track == .premium), hereWhenLocked: true)
    }

    private func openRules() { store.push(.boxChances(.free), hereWhenLocked: true) }

    private func header(_ s: SeasonSummary) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { seasonTitle(s); Spacer(minLength: MB.Space.s); prizePill(s) }
            VStack(alignment: .leading, spacing: MB.Space.s) { seasonTitle(s); prizePill(s) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("season-hero")
    }

    private func seasonTitle(_ s: SeasonSummary) -> some View {
        let days: String = RealTimeWords.daysLeft(s.daysLeft)
        return HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(s.name).mbText(.cardTitle).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
            if s.lastDays { MBStatusPill(text: days, state: .tight) }
            else { Text(days).mbText(.caption, color: MB.inkSoft).monospacedDigit() }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func prizePill(_ s: SeasonSummary) -> some View {
        if let prize = s.grandPrize {
            Button { open(prize) } label: {
                HStack(spacing: MB.Space.xs) {
                    PassPicture(reward: prize.node.reward, size: 30)
                    Text("Tier \(prize.tier) prize").mbText(.caption)
                    MBIconView(.chevron, size: 12, color: MB.ink)
                }
                .padding(.horizontal, MB.Space.s)
                .padding(.vertical, MB.Space.xs)
                .background(Capsule().fill(palette.surface))
                .overlay(Capsule().strokeBorder(tint.opacity(0.7), lineWidth: MB.Stroke.rim))
                .contentShape(Capsule())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Tier \(prize.tier) prize, " + prize.node.title)
            .accessibilityIdentifier("season-end-prize")
        }
    }

    private func spotlight(_ slot: PassSlot, _ s: SeasonSummary) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        let ready: Bool = slot.node.state == .ready
        let overline: String = (ready ? "Ready" : (slot.track == .premium ? "Pass reward" : "Free reward")) + " \u{00B7} Tier \(slot.tier)"
        return Button { open(slot) } label: {
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(overline.uppercased()).mbText(.overline, color: MB.brass)
                    Text(slot.node.title).mbText(.cardTitle).multilineTextAlignment(.leading)
                    Text(spotState(slot, s)).mbText(.caption)
                        .padding(.horizontal, MB.Space.s).padding(.vertical, MB.Space.xs)
                        .background(Capsule().fill(palette.well))
                    Spacer(minLength: MB.Space.xs)
                    Text("See it big").mbText(.caption, color: MB.brass)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !type.isAccessibilitySize { PassFigure(reward: slot.node.reward, width: 112, height: 124) }
            }
            .padding(.leading, MB.Space.l)
            .padding(.trailing, type.isAccessibilitySize ? MB.Space.l : MB.Space.s)
            .background {
                ZStack {
                    shape.fill(palette.surface)
                    shape.fill(LinearGradient(colors: [tint.opacity(0.06), tint.opacity(0.4)], startPoint: .leading, endPoint: .trailing))
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(tint.opacity(0.5), lineWidth: MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(overline + ", " + slot.node.title + ", " + spotState(slot, s))
        .accessibilityIdentifier("season-next")
    }

    private func spotState(_ slot: PassSlot, _ s: SeasonSummary) -> String {
        if !slot.node.drawn { return "Drawing coming" }
        switch slot.node.state {
        case .ready: return s.ready == 1 ? "Your reward" : "1 of your \(s.ready) rewards"
        case .claimed: return "Yours"
        case .locked: return slot.tier - s.tier == 1 ? "1 tier to go" : "\(slot.tier - s.tier) tiers to go"
        case .reached, .premiumLocked: return "Not yours yet"
        }
    }

    private func progress(_ s: SeasonSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) { tierWords(s); Spacer(minLength: MB.Space.s); toNext(s) }
                VStack(alignment: .leading, spacing: MB.Space.xxs) { tierWords(s); toNext(s) }
            }
            MBProgressBar(fraction: s.progress, tint: MB.brass, height: 8)
            ViewThatFits(in: .horizontal) {
                HStack { playWords; Spacer(minLength: MB.Space.s); missionsLink }
                VStack(alignment: .leading, spacing: 0) { playWords; missionsLink }
            }
        }
    }

    private func tierWords(_ s: SeasonSummary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
            Text("Tier \(s.tier)").mbText(.name).monospacedDigit().contentTransition(.numericText())
            Text("of \(s.tierCount)").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func toNext(_ s: SeasonSummary) -> some View {
        Text(s.complete ? "Every tier reached" : "\(s.pointsToNext) points to tier \(s.tier + 1)")
            .mbText(.caption, color: MB.brass)
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    private var playWords: some View {
        Text("Play points today: \(playXPToday) of \(PlayerLevel.passPlayXPPerDay).")
            .mbText(.caption, color: MB.inkSoft)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("season-play-xp")
    }

    private var missionsLink: some View {
        Button("Do missions") { MBHaptics.play(.tick); missions() }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .accessibilityIdentifier("season-do-missions")
    }

    private func endingCard(_ ending: String, _ s: SeasonSummary) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            if s.ready > 0 { Text(s.ready == 1 ? "1 reward waits for you" : "\(s.ready) rewards wait for you").mbText(.cardTitle) }
            Text(ending).mbText(.caption)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .background(shape.fill(palette.surface))
        .overlay(shape.strokeBorder(MBInk(MB.loss), lineWidth: MB.Stroke.rim))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("season-ending")
    }

    private func waiting(_ s: SeasonSummary) -> some View {
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : 3)
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card * 0.6, style: .continuous)
        return VStack(spacing: MB.Space.s) {
            LazyVGrid(columns: columns, spacing: MB.Space.s) {
                ForEach(s.readySlots.prefix(columns.count)) { (slot: PassSlot) in
                    Button { open(slot) } label: {
                        VStack(spacing: MB.Space.xs) {
                            PassPicture(reward: slot.node.reward, size: 84)
                            Text(slot.node.title).mbText(.caption, color: MB.brassInk).multilineTextAlignment(.center)
                            Text("\(slot.trackName) \u{00B7} tier \(slot.tier)").mbText(.micro, color: MB.brassInk)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(MB.Space.s)
                        .background(shape.fill(tint))
                        .contentShape(shape)
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("season-reward-" + slot.id)
                }
            }
            if s.ready > columns.count {
                Text("and \(s.ready - columns.count) more").mbText(.caption, color: MB.inkSoft).monospacedDigit()
            }
            if let prize = s.grandPrize, prize.node.state != .claimed, prize.node.state != .ready {
                MBRow(title: "Tier \(prize.tier) prize", subtitle: s.complete ? prize.node.title : "\(prize.tier - s.tier) tiers to go", leading: {
                    PassPicture(reward: prize.node.reward, size: 44)
                }, trailing: {
                    MBChip(title: "See") { open(prize) }
                })
                .mbCard()
            }
        }
    }

    @ViewBuilder private func actions(_ s: SeasonSummary) -> some View {
        let buy: Bool = !s.premium && !premiumWaiting && s.daysLeft > 0
        VStack(spacing: MB.Space.s) {
            if s.ready > 0 {
                Button(claimWords(s)) { claiming = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("season-claim-all")
                if buy {
                    Button(passWords) { MBHaptics.play(.tick); upgrade() }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .accessibilityIdentifier("unlock-battle-pass")
                }
            } else if buy {
                Button(passWords) { MBHaptics.play(.tick); upgrade() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("unlock-battle-pass")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var passWords: String {
        "Get the pass" + (purchases.price(.seasonBundle).map { " \u{00B7} " + $0 } ?? "")
    }

    private func claimWords(_ s: SeasonSummary) -> String {
        if s.ready == 1 { return "Claim 1 reward" }
        return s.premium ? "Claim all \(s.ready)" : "Claim \(s.ready) free rewards"
    }

    private func ownedRow(_ s: SeasonSummary) -> some View {
        MBRow(title: "Your season rewards", subtitle: s.owned.count == 1 ? "1 to use" : "\(s.owned.count) to use", leading: {
            MBIconView(.gift, size: 24, color: MB.brass)
        }, trailing: {
            MBChip(title: "See") { store.push(.passRewards, hereWhenLocked: true) }
                .accessibilityIdentifier("season-collection")
        })
        .mbCard()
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
                    Button("Claim (\(b.ready))") {
                        PassClaiming.claimBonus(premium: premium, store: store)
                        rebuild()
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .mbFixedUnlessLarge()
                    .accessibilityIdentifier("season-bonus-claim")
                }
            }
            MBProgressBar(fraction: b.progress, tint: MB.brass, height: 4)
            Text("\(b.xpIntoStep) / \(b.xpPerStep) points to the next bonus: \(b.next)")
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

    private var claimTitle: String {
        let n: Int = summary?.ready ?? 0
        return n == 1 ? "Claim 1 reward" : "Claim \(n) rewards"
    }

    private var premiumNote: some View {
        Text("Your Plus is still being added to your account. Pass rewards open as soon as it is.")
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("season-premium-waiting")
    }

    private func claimAll() {
        guard let moment = PassClaiming.claimAll(premium: premium, store: store) else { return }
        rebuild()
        celebrated(moment)
    }
}

private struct SeasonBuildKey: Equatable {
    let pass: SeasonPass
    let day: Int
    let premium: Bool
    let settled: String?
}
