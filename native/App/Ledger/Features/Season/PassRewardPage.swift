import SwiftUI
import GameCore
import Simulation

struct PassRewardPage: View {
    let tier: Int
    let premiumTrack: Bool

    @State private var picked: PassPick?

    var body: some View {
        let pick: PassPick = picked ?? PassPick(tier: tier, premium: premiumTrack)
        let grand: Bool = pick.premium && pick.tier == SeasonPass.tierCount
        PassRewardContent(pick: pick, picked: $picked)
            .mbScreen(title: grand ? "Grand prize" : "Tier \(pick.tier)",
                      subtitle: grand ? "Tier \(pick.tier)" : (pick.premium ? "Pass reward" : "Free reward")) { MBGoldPill(id: "passReward") }
    }
}

private struct PassRewardContent: View {
    let pick: PassPick
    @Binding var picked: PassPick?

    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @ObservedObject private var model = SeasonModel.shared
    @State private var moment: ClaimMomentContent?

    private var premium: Bool { model.premiumClaimable(plus: ent.hasPlusPerks, founder: ent.isFounder) }
    private var premiumWaiting: Bool { model.premiumWaiting(plus: ent.hasPlusPerks, founder: ent.isFounder) }

    var body: some View {
        let s: SeasonSummary = SeasonSummary.make(pass: model.pass, premium: premium, today: model.today, settled: nil)
        let slot: PassSlot? = s.slot(pick.tier, pick.premium ? .premium : .free)
        let grand: Bool = slot.map { $0.tier == s.tierCount && $0.track == .premium } ?? false
        ScrollView {
            if let slot {
                VStack(spacing: MB.Space.m) {
                    stage(slot, grand: grand)
                    words(slot, s, grand: grand)
                    if grand { freePrize(s) } else { strip(slot, s) }
                    action(slot, s)
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.m)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .scrollIndicators(.hidden)
        .overlay {
            if let m = moment {
                ClaimMoment(content: m, tint: palette.ink(MB.brass, accent), done: { withAnimation(MBMotion.exit) { moment = nil } })
                    .id(m.id)
            }
        }
        .accessibilityIdentifier("season-reward-page")
        .task { if !purchases.catalogLoaded { await purchases.loadProducts() } }
    }

    private func stage(_ slot: PassSlot, grand: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        let tint: Color = palette.ink(MB.brass, accent)
        return VStack(spacing: MB.Space.s) {
            if slot.node.state != .claimed && slot.isOutfit && slot.node.drawn {
                HStack(spacing: MB.Space.xs) {
                    MBIconView(.lock, size: 12, color: MB.brass)
                    Text("Trying it on").mbText(.caption)
                }
                .padding(.horizontal, MB.Space.m).padding(.vertical, MB.Space.xs)
                .background(Capsule().fill(palette.well))
            }
            PassFigure(reward: slot.node.reward, width: 280, height: 320)
                .frame(maxWidth: .infinity)
                .background {
                    if grand {
                        shape.fill(RadialGradient(colors: [tint.opacity(0.6), tint.opacity(0.15)], center: .center, startRadius: 10, endRadius: 240))
                    }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(tint.opacity(grand ? 0.8 : 0), lineWidth: MB.Stroke.rim))
        }
    }

    private func words(_ slot: PassSlot, _ s: SeasonSummary, grand: Bool) -> some View {
        VStack(spacing: MB.Space.xs) {
            Text(slot.node.title).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            if !slot.node.reward.detail.isEmpty { Text(slot.node.reward.detail).mbText(.caption, color: MB.inkSoft) }
            Text(standing(slot, s)).mbText(.body).accessibilityIdentifier("season-reward-standing")
            if !slot.node.drawn && slot.node.state != .claimed { PassDrawingNote() }
            if slot.node.reward.kind == .box {
                Button("Box chances and rules") { MBHaptics.play(.tick); store.push(.boxChances(.free), hereWhenLocked: true) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func standing(_ slot: PassSlot, _ s: SeasonSummary) -> String {
        let away: Int = slot.tier - s.tier
        let togo: String = away == 1 ? "1 tier to go." : "\(away) tiers to go."
        switch slot.node.state {
        case .claimed: return "It is yours."
        case .ready: return "It is yours to claim."
        case .reached: return "You passed tier \(slot.tier)."
        case .locked: return togo
        case .premiumLocked:
            return away > 0 ? togo + " It comes with the pass." : "You passed tier \(slot.tier). Get the pass and it is yours."
        }
    }

    @ViewBuilder private func strip(_ slot: PassSlot, _ s: SeasonSummary) -> some View {
        let row: [PassSlot] = s.outfits(slot.track)
        if slot.isOutfit && row.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(row) { (other: PassSlot) in thumb(other, on: other.id == slot.id) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func thumb(_ other: PassSlot, on: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card * 0.6, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            picked = PassPick(tier: other.tier, premium: other.track == .premium)
        } label: {
            VStack(spacing: MB.Space.xxs) {
                PassPicture(reward: other.node.reward, size: 56)
                Text("Tier \(other.tier)").mbText(.micro).fixedSize()
            }
            .padding(MB.Space.xs)
            .background(shape.fill(palette.surface))
            .overlay(shape.strokeBorder(on ? palette.ink(MB.brass, accent) : palette.hair, lineWidth: on ? MB.Stroke.rim : MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("Tier \(other.tier), " + other.node.title)
    }

    @ViewBuilder private func freePrize(_ s: SeasonSummary) -> some View {
        if let free = s.slot(s.tierCount, .free) {
            MBRow(title: "Free players get", subtitle: "the \(free.node.title) at tier \(free.tier)", leading: {
                PassPicture(reward: free.node.reward, size: 48)
            }, trailing: {
                MBChip(title: "See") { picked = PassPick(tier: free.tier, premium: false) }
            })
            .mbCard()
        }
    }

    @ViewBuilder private func action(_ slot: PassSlot, _ s: SeasonSummary) -> some View {
        switch slot.node.state {
        case .ready:
            Button("Claim") {
                if let m = PassClaiming.claim(slot.tier, slot.track, premium: premium, store: store) { withAnimation(MBMotion.enter) { moment = m } }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("season-claim-\(slot.track == .premium ? "premium" : "free")-\(slot.tier)")
        case .claimed:
            if slot.node.reward.kind.isEquippable {
                if model.pass.equipped[slot.node.reward.kind.rawValue] == slot.node.reward.id {
                    MBStatusPill(text: "In use", state: .ok)
                } else {
                    Button("Use it") { MBHaptics.play(.stamp); _ = model.equip(slot.node.reward.id) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                }
            } else if slot.isOutfit {
                Button("Wear it in My look") { MBHaptics.play(.tick); store.push(.customise, hereWhenLocked: true) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
            }
        case .reached, .locked, .premiumLocked:
            if slot.track == .premium && !premium && !premiumWaiting && s.daysLeft > 0 {
                Button("Get the pass" + (purchases.price(.seasonBundle).map { " \u{00B7} " + $0 } ?? "")) {
                    MBHaptics.play(.tick)
                    store.push(.passBuy, hereWhenLocked: true)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("unlock-battle-pass")
            }
        }
    }
}

private struct PassPick: Equatable {
    let tier: Int
    let premium: Bool
}
