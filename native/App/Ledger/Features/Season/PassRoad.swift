import SwiftUI
import Simulation

struct PassRoad: View {
    let summary: SeasonSummary
    let open: (PassSlot) -> Void
    let openRules: () -> Void

    @State private var position: Int?
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @Environment(\.dynamicTypeSize) private var type

    private var tint: Color { palette.ink(MB.brass, accent) }
    @ScaledMetric(relativeTo: .caption2) private var labelHeight: CGFloat = 14
    private var column: CGFloat { type.isAccessibilitySize ? 132 : 82 }
    private var picture: CGFloat { type.isAccessibilitySize ? 76 : 40 }
    private var freeHeight: CGFloat { picture + (type.isAccessibilitySize ? 100 : 36) }
    private var passHeight: CGFloat { freeHeight + 6 }
    private static let node: CGFloat = 26
    private var gap: CGFloat { MB.Space.xs }
    private var trackHeight: CGFloat { freeHeight + passHeight + labelHeight + Self.node + gap * 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            ViewThatFits(in: .horizontal) {
                HStack { freeLabel; Spacer(minLength: MB.Space.s); rules }
                VStack(alignment: .leading, spacing: 0) { freeLabel; rules }
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 0) {
                    ForEach(summary.nodes) { (n: TierNode) in tierColumn(n).id(n.id) }
                }
                .scrollTargetLayout()
            }
            .scrollPosition(id: $position, anchor: .leading)
            .scrollIndicators(.hidden)
            .frame(height: trackHeight)
            .overlay(alignment: .topLeading) {
                Text("Pass").mbText(.overline, color: MB.brass)
                    .frame(height: labelHeight)
                    .padding(.top, freeHeight + Self.node + gap * 2)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .trailing) { forward }
            .accessibilityIdentifier("season-track")
        }
        .onAppear { position = max(1, min(summary.tierCount - 3, summary.tier - 3)) }
    }

    private var freeLabel: some View { Text("Free").mbText(.overline, color: MB.inkSoft) }

    private var rules: some View {
        Button("Box chances and rules") { MBHaptics.play(.tick); openRules() }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .accessibilityIdentifier("season-box-odds")
    }

    private var forward: some View {
        Button {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.enter) { position = min(summary.tierCount, (position ?? 1) + 4) }
        } label: {
            Circle().fill(palette.surface)
                .frame(width: 32, height: 32)
                .overlay { MBIconView(.chevron, size: 14, color: MB.ink) }
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Circle())
        }
        .buttonStyle(MBPressStyle())
        .offset(y: freeHeight + gap + Self.node / 2 - trackHeight / 2)
        .accessibilityLabel("Later tiers")
        .accessibilityIdentifier("season-track-forward")
    }

    private func tierColumn(_ n: TierNode) -> some View {
        VStack(spacing: gap) {
            cell(n.free, tier: n.id, track: .free, height: freeHeight)
            rail(n)
            Color.clear.frame(height: labelHeight)
            cell(n.premium, tier: n.id, track: .premium, height: passHeight)
        }
        .frame(width: column)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("season-tier-\(n.id)")
    }

    private func rail(_ n: TierNode) -> some View {
        let reached: Bool = n.id <= summary.tier
        let here: Bool = n.id == max(1, summary.tier)
        return ZStack {
            HStack(spacing: 0) {
                Rectangle().fill(reached ? tint : palette.track).opacity(n.id == 1 ? 0 : 1)
                Rectangle().fill(n.id < summary.tier ? tint : palette.track).opacity(n.id == summary.tierCount ? 0 : 1)
            }
            .frame(height: 3)
            Circle().fill(palette.ground).frame(width: Self.node, height: Self.node)
            Circle().fill(reached ? tint.opacity(here ? 0.5 : 0.25) : palette.well).frame(width: Self.node, height: Self.node)
            Circle().strokeBorder(reached ? tint : palette.hair, lineWidth: here ? 3 : MB.Stroke.rim).frame(width: Self.node, height: Self.node)
            Text("\(n.id)").mbText(.smallFigure, color: reached ? MB.ink : MB.inkSoft).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .scaleEffect(here ? 1.15 : 1)
        .frame(height: Self.node)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(here ? "Tier \(n.id), you are here" : "Tier \(n.id)")
    }

    @ViewBuilder private func cell(_ r: NodeReward?, tier: Int, track: SeasonPass.Track, height: CGFloat) -> some View {
        if let r {
            let slot = PassSlot(tier: tier, track: track, node: r)
            let shape = RoundedRectangle(cornerRadius: MB.Radius.card * 0.6, style: .continuous)
            let ready: Bool = r.state == .ready
            Button { open(slot) } label: {
                VStack(spacing: MB.Space.xxs) {
                    PassPicture(reward: r.reward, size: picture)
                    Text(r.roadTitle).mbText(.micro, color: ready ? MB.brassInk : MB.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(type.isAccessibilitySize ? 3 : 2)
                        .minimumScaleFactor(0.8)
                }
                .padding(MB.Space.xxs)
                .frame(width: column - MB.Space.xs, height: height)
                .background(shape.fill(ready ? tint : palette.surface))
                .overlay(shape.strokeBorder(ready ? tint : palette.hair, lineWidth: MB.Stroke.hair))
                .overlay(alignment: .topTrailing) { badge(r.state) }
                .opacity(r.state == .locked ? 0.75 : 1)
                .contentShape(shape)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Tier \(tier), \(slot.trackName), \(r.title), \(Self.stateWords(r.state))")
            .accessibilityIdentifier("season-reward-" + slot.id)
        } else {
            Capsule().fill(palette.track).frame(width: 16, height: 4)
                .frame(width: column, height: height)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func badge(_ state: NodeState) -> some View {
        switch state {
        case .premiumLocked:
            Circle().fill(palette.ground).frame(width: 20, height: 20)
                .overlay { MBIconView(.lock, size: 11, color: MB.ink) }
                .padding(MB.Space.xxs)
        case .claimed:
            Circle().fill(MBInk(MB.gain)).frame(width: 20, height: 20)
                .overlay { MBIconView(.check, size: 11, color: MB.gainInk) }
                .padding(MB.Space.xxs)
        default:
            EmptyView()
        }
    }

    static func stateWords(_ s: NodeState) -> String {
        switch s {
        case .claimed: return "claimed"
        case .ready: return "ready to claim"
        case .reached: return "reached"
        case .locked: return "not reached yet"
        case .premiumLocked: return "needs the pass"
        }
    }
}
