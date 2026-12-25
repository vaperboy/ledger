import SwiftUI
import Simulation

struct MBSeasonTrack: View {
    let summary: SeasonSummary
    var tint: Color = MB.brass
    let onClaim: (_ tier: Int, _ track: SeasonPass.Track) -> Void
    let onPreview: (Unlockable, String?) -> Void
    @Binding var focus: Int?

    @State private var position: Int?
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    private var columnWidth: CGFloat { type.isAccessibilitySize ? Self.largeColumn : Self.column }
    private var cellLimit: CGFloat? { type.isAccessibilitySize ? nil : Self.cellHeight }

    private static let largeColumn: CGFloat = 240
    private static let column: CGFloat = 168
    private static let picture: CGFloat = 112
    private static let cellHeight: CGFloat = 248
    private static let node: CGFloat = 36

    var body: some View {
        ScrollView(.horizontal) {
            Group {
                if type.isAccessibilitySize {
                    HStack(alignment: .top, spacing: 0) { columns }
                } else {
                    LazyHStack(alignment: .top, spacing: 0) { columns }
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $position, anchor: .center)
        .scrollIndicators(.hidden)
        .onAppear { position = min(summary.tierCount, max(1, focus ?? summary.tier)) }
        .onChange(of: focus) { _, target in
            guard let target else { return }
            withAnimation(MBMotion.enter) { position = target }
            focus = nil
        }
        .accessibilityIdentifier("season-track")
    }

    private var columns: some View {
        ForEach(summary.nodes) { (n: TierNode) in
            tierColumn(n)
                .id(n.id)
                .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] view, phase in
                    view.scaleEffect(phase.isIdentity || reduceMotion ? 1 : 0.92)
                        .opacity(phase.isIdentity || reduceMotion ? 1 : 0.7)
                }
        }
    }

    private func tierColumn(_ n: TierNode) -> some View {
        let here: Bool = n.id == max(1, summary.tier)
        return VStack(spacing: MB.Space.s) {
            rail(n, here: here)
            cell(n.premium, tier: n.id, track: .premium, here: here)
            cell(n.free, tier: n.id, track: .free, here: here)
        }
        .padding(.horizontal, MB.Space.xs)
        .frame(width: columnWidth)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("season-tier-\(n.id)")
    }

    private func rail(_ n: TierNode, here: Bool) -> some View {
        let reached: Bool = n.id <= summary.tier
        return VStack(spacing: MB.Space.xxs) {
            ZStack {
                HStack(spacing: 0) {
                    Rectangle().fill(reached ? tint : palette.track).opacity(n.id == 1 ? 0 : 1)
                    Rectangle().fill(n.id < summary.tier ? tint : palette.track).opacity(n.id == summary.tierCount ? 0 : 1)
                }
                .frame(height: 4)
                .padding(.horizontal, -MB.Space.xs)
                Circle().fill(palette.ground).frame(width: Self.node, height: Self.node)
                Circle().fill(reached ? tint.opacity(here ? 0.55 : 0.3) : palette.well).frame(width: Self.node, height: Self.node)
                Circle().strokeBorder(reached ? tint : palette.hair, lineWidth: MB.Stroke.rim).frame(width: Self.node, height: Self.node)
                Text("\(n.id)").mbText(.smallFigure, color: reached ? MB.ink : MB.inkSoft).monospacedDigit()
            }
            .scaleEffect(here ? 1.2 : 1)
            .frame(height: Self.node * 1.3)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tier \(n.id)")
            Text(here ? "You are here" : " ").mbText(.caption, color: MB.brass)
        }
    }

    @ViewBuilder private func cell(_ r: NodeReward?, tier: Int, track: SeasonPass.Track, here: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        let label: String = track == .premium ? "Premium" : "Free"
        if let r {
            let dim: Bool = r.state == .locked || r.state == .premiumLocked
            let lit: Bool = r.state == .ready || here
            VStack(spacing: MB.Space.xs) {
                Text(label).mbText(.overline, color: track == .premium ? MB.brass : MB.inkSoft)
                Button {
                    onPreview(r.item, lockNote(r.state, tier: tier))
                } label: {
                    ZStack {
                        Circle().fill(RadialGradient(colors: [tint.opacity(dim ? 0.12 : 0.45), .clear], center: .center, startRadius: 4, endRadius: Self.picture * 0.6))
                        RewardFace(item: r.item, skin: r.skin, size: Self.picture * 0.86)
                    }
                    .frame(width: Self.picture, height: Self.picture)
                    .saturation(dim ? 0.7 : 1)
                    .opacity(dim ? 0.8 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if r.state == .premiumLocked {
                            Circle().fill(palette.ground)
                                .frame(width: 28, height: 28)
                                .overlay { MBIconView(.lock, size: 14, color: MB.ink) }
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if r.state == .claimed {
                            Circle().fill(MBInk(MB.gain))
                                .frame(width: 24, height: 24)
                                .overlay { MBIconView(.check, size: 14, color: MB.gainInk) }
                                .transition(.scale)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Tier \(tier), \(label), \(r.title), \(stateText(r.state, tier: tier))")
                Text(r.title).mbText(.caption, color: dim ? MB.inkSoft : MB.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                stateLine(r, tier: tier, track: track)
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: Self.cellHeight, maxHeight: cellLimit, alignment: .top)
            .background {
                ZStack {
                    shape.fill(palette.surface)
                    if track == .premium { shape.fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.08)], startPoint: .top, endPoint: .bottom)) }
                }
            }
            .overlay(shape.strokeBorder(lit ? tint : palette.hair, lineWidth: lit ? MB.Stroke.rim : MB.Stroke.hair))
            .shadow(color: tint.opacity(r.state == .ready ? 0.6 : 0), radius: MB.Space.s)
            .animation(MBMotion.reward, value: r.state)
        } else {
            VStack(spacing: MB.Space.xs) {
                Text(label).mbText(.overline, color: MB.inkFaint)
                Text("No reward").mbText(.caption, color: MB.inkFaint)
                Spacer(minLength: 0)
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: Self.cellHeight, maxHeight: cellLimit, alignment: .top)
            .background(shape.fill(palette.surface).opacity(0.5))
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
