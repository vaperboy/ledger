import SwiftUI
import Simulation

struct MBSeasonTrack: View {
    let summary: SeasonSummary
    var tint: Color = MB.brass
    let onClaim: (_ tier: Int, _ track: SeasonPass.Track) -> Void
    let onPreview: (Unlockable, String?) -> Void
    @Binding var focus: Int?

    @State private var position: Int?

    private static let column: CGFloat = 168
    private static let picture: CGFloat = 112
    private static let cellHeight: CGFloat = 236

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(summary.nodes) { (n: TierNode) in
                    tierColumn(n).id(n.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $position, anchor: .center)
        .scrollIndicators(.hidden)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onAppear { position = min(summary.tierCount, max(1, focus ?? summary.tier)) }
        .onChange(of: focus) { _, target in
            guard let target else { return }
            withAnimation(MBMotion.enter) { position = target }
            focus = nil
        }
        .accessibilityIdentifier("season-track")
    }

    private func tierColumn(_ n: TierNode) -> some View {
        let here: Bool = n.id == summary.tier
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Tier \(n.id)").mbText(.name, color: n.id <= summary.tier ? MB.ink : MB.inkSoft).monospacedDigit()
                Text(here ? "You are here" : " ").mbText(.caption, color: MB.brass)
            }
            cell(n.premium, tier: n.id, track: .premium, here: here)
            cell(n.free, tier: n.id, track: .free, here: here)
        }
        .frame(width: Self.column, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("season-tier-\(n.id)")
    }

    @ViewBuilder private func cell(_ r: NodeReward?, tier: Int, track: SeasonPass.Track, here: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous)
        let label: String = track == .premium ? "Premium" : "Free"
        if let r {
            let dim: Bool = r.state == .locked || r.state == .premiumLocked
            VStack(spacing: MB.Space.xs) {
                Text(label).mbText(.overline, color: MB.inkFaint)
                Button {
                    onPreview(r.item, lockNote(r.state, tier: tier))
                } label: {
                    ZStack {
                        Circle().fill(MB.portraitWell)
                        if let skin = r.skin {
                            SkinFace(item: skin, width: Self.picture * 0.86)
                        } else {
                            RewardPicture(item: r.item, size: Self.picture * 0.86)
                        }
                        Circle().strokeBorder(MBInk(r.state == .ready ? MB.brassHi : MB.brass), lineWidth: MB.Stroke.rim)
                    }
                    .frame(width: Self.picture, height: Self.picture)
                    .saturation(dim ? 0 : 1)
                    .opacity(dim ? 0.5 : 1)
                    .overlay {
                        if r.state == .premiumLocked { MBIconView(.lock, size: 16, color: MB.ink) }
                    }
                    .overlay(alignment: .topTrailing) {
                        if r.state == .claimed {
                            Circle().fill(MBInk(MB.gain))
                                .frame(width: 20, height: 20)
                                .overlay { MBIconView(.check, size: 12, color: MB.gainInk) }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tier \(tier), \(label), \(r.title), \(stateText(r.state, tier: tier))")
                Text(r.title).mbText(.caption, color: dim ? MB.inkSoft : MB.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                stateLine(r, tier: tier, track: track)
                Spacer(minLength: 0)
            }
            .padding(MB.Space.s)
            .frame(width: Self.column, height: Self.cellHeight, alignment: .top)
            .background {
                if track == .premium { shape.fill(LinearGradient(colors: [tint.opacity(0.4), tint.opacity(0.18)], startPoint: .top, endPoint: .bottom)) }
                else { shape.fill(MBInk(MB.well)) }
            }
            .overlay(shape.strokeBorder(MBInk(r.state == .ready ? MB.brassHi : (here ? MB.brass : MB.hair)), lineWidth: r.state == .ready ? MB.Stroke.rim : MB.Stroke.hair))
            .animation(MBMotion.reward, value: r.state)
        } else {
            VStack(spacing: MB.Space.xs) {
                Text(label).mbText(.overline, color: MB.inkFaint)
                Text("No reward").mbText(.caption, color: MB.inkFaint)
                Spacer(minLength: 0)
            }
            .padding(MB.Space.s)
            .frame(width: Self.column, height: Self.cellHeight, alignment: .top)
            .background(shape.fill(MBInk(MB.well).opacity(0.5)))
        }
    }

    @ViewBuilder private func stateLine(_ r: NodeReward, tier: Int, track: SeasonPass.Track) -> some View {
        switch r.state {
        case .ready:
            Button("Claim") { onClaim(tier, track) }
                .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                .accessibilityIdentifier("season-claim-\(track == .premium ? "premium" : "free")-\(tier)")
        case .claimed:
            Text("Claimed").mbText(.caption, color: MB.gain)
        case .reached:
            Text("Reached").mbText(.caption, color: MB.inkSoft)
        case .locked:
            Text("Reach tier \(tier)").mbText(.caption, color: MB.inkSoft)
        case .premiumLocked:
            Text("Needs the premium track").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stateText(_ s: NodeState, tier: Int) -> String {
        switch s {
        case .claimed: return "claimed"
        case .ready: return "ready to claim"
        case .reached: return "reached"
        case .locked: return "not reached yet"
        case .premiumLocked: return "locked, needs the premium track"
        }
    }

    private func lockNote(_ s: NodeState, tier: Int) -> String? {
        switch s {
        case .claimed: return nil
        case .ready, .reached: return "Claim this tier in the pass to use it."
        case .locked: return "Reach tier \(tier)"
        case .premiumLocked: return "Needs the premium track"
        }
    }
}
