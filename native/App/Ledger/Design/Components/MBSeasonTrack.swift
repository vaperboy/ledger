import SwiftUI
import Simulation

final class SeasonNodeFrames {
    var frames: [String: CGRect] = [:]

    static func key(_ track: SeasonPass.Track, _ tier: Int) -> String { track.rawValue + String(tier) }
}

struct MBSeasonTrack: View {
    let summary: SeasonSummary
    let onClaim: (_ tier: Int, _ track: SeasonPass.Track, _ from: CGRect) -> Void
    let onPreview: (Unlockable, String?) -> Void
    let nodeFrames: SeasonNodeFrames
    @Binding var focus: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private static let column: CGFloat = 96
    private static let height: CGFloat = 260
    private static let node: CGFloat = 44
    private static let chipZone: CGFloat = 40
    private static let top: CGFloat = 8
    private static let railY: CGFloat = top + node + chipZone + 16 + 10

    private var markerX: CGFloat {
        CGFloat(max(0, summary.markerPosition - 1)) * Self.column + Self.column / 2
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(summary.nodes) { n in
                        columnView(n).id(n.id)
                    }
                }
                .frame(height: Self.height)
                .overlay(alignment: .topLeading) { marker }
            }
            .scrollIndicators(.hidden)
            .onAppear { scroll(proxy) }
            .onChange(of: focus) { scroll(proxy) }
        }
        .frame(height: Self.height)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let target = focus else { return }
        proxy.scrollTo(target, anchor: .center)
        focus = nil
    }

    private var marker: some View {
        Circle()
            .fill(MB.litBrass)
            .overlay(Circle().strokeBorder(MB.brassHi, lineWidth: MB.Stroke.hair))
            .shadow(color: MB.glowHot, radius: 6)
            .frame(width: 20, height: 20)
            .offset(x: markerX - 10, y: Self.railY - 10)
            .animation(MBMotion.enter, value: markerX)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tier \(summary.tier) of \(summary.tierCount), \(summary.xpIntoTier) of \(summary.xpPerTier) XP")
    }

    private func columnView(_ n: TierNode) -> some View {
        let reached: Bool = n.id <= summary.tier
        return VStack(spacing: 0) {
            nodeView(n.premium, tier: n.id, track: .premium, showsLabel: n.id == 1)
            Color.clear.frame(height: 16)
            rail(index: n.id - 1)
            Text("\(n.id)")
                .mbText(.micro, color: reached ? MB.brassHi : MB.inkFaint)
                .frame(height: 16)
            Color.clear.frame(height: 16)
            nodeView(n.free, tier: n.id, track: .free, showsLabel: false)
        }
        .padding(.top, Self.top)
        .frame(width: Self.column, height: Self.height, alignment: .top)
    }

    private func rail(index: Int) -> some View {
        let start: CGFloat = CGFloat(index) * Self.column
        let travelled: CGFloat = min(Self.column, max(0, markerX - start))
        let first: Bool = index == 0
        let last: Bool = index == summary.tierCount - 1
        return ZStack(alignment: .leading) {
            Rectangle().fill(MB.well)
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair).frame(maxHeight: .infinity, alignment: .top)
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair).frame(maxHeight: .infinity, alignment: .bottom)
            Rectangle().fill(MB.litBrass).frame(width: travelled)
                .shadow(color: MB.glowHot, radius: 4)
                .animation(MBMotion.enter, value: travelled)
        }
        .frame(width: Self.column - (first ? Self.column / 2 : 0) - (last ? Self.column / 2 : 0), height: 6)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: first ? 3 : 0, bottomLeadingRadius: first ? 3 : 0, bottomTrailingRadius: last ? 3 : 0, topTrailingRadius: last ? 3 : 0))
        .frame(width: Self.column, height: 20, alignment: first ? .trailing : .leading)
        .accessibilityHidden(true)
    }

    private func nodeView(_ r: NodeReward?, tier: Int, track: SeasonPass.Track, showsLabel: Bool) -> some View {
        return VStack(spacing: 0) {
            if let r {
                well(r, tier: tier, track: track)
                chipArea(r, tier: tier, track: track, showsLabel: showsLabel).frame(height: Self.chipZone)
            } else {
                Color.clear.frame(height: Self.node + Self.chipZone)
            }
        }
        .frame(width: Self.column, height: Self.node + Self.chipZone, alignment: .top)
    }

    @ViewBuilder private func chipArea(_ r: NodeReward?, tier: Int, track: SeasonPass.Track, showsLabel: Bool) -> some View {
        if let r, r.state == .ready {
            MBChip(title: "Claim", isSelected: true) {
                onClaim(tier, track, nodeFrames.frames[SeasonNodeFrames.key(track, tier)] ?? .zero)
            }
            .padding(.top, MB.Space.xs)
            .frame(maxHeight: .infinity, alignment: .top)
        } else if showsLabel {
            Text("Premium").mbText(.micro, color: MB.inkFaint)
                .padding(.top, MB.Space.xs)
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            Color.clear
        }
    }

    private func well(_ r: NodeReward, tier: Int, track: SeasonPass.Track) -> some View {
        let dim: Bool = r.state == .locked || r.state == .premiumLocked
        let rim: Color = r.state == .ready ? MB.brassHi.opacity(pulse ? 1 : 0.4) : MB.brass
        return Button {
            onPreview(r.item, lockNote(r.state, tier: tier))
        } label: {
            ZStack {
                Circle().fill(MB.portraitWell)
                if let skin = r.skin {
                    SkinFace(item: skin, width: Self.node * 0.74)
                } else {
                    RewardPicture(item: r.item, size: Self.node * 0.74)
                }
                Circle().strokeBorder(rim, lineWidth: MB.Stroke.rim)
            }
            .frame(width: Self.node, height: Self.node)
            .saturation(dim ? 0 : 1)
            .opacity(dim ? 0.5 : 1)
            .overlay {
                if r.state == .premiumLocked { MBIconView(.lock, size: 12, color: MB.ink) }
            }
            .overlay(alignment: .topTrailing) {
                if r.state == .claimed {
                    Circle().fill(MB.gain)
                        .frame(width: 16, height: 16)
                        .overlay { MBIconView(.check, size: 10, color: MB.gainInk) }
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(MBMotion.reward, value: r.state)
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            nodeFrames.frames[SeasonNodeFrames.key(track, tier)] = frame
        }
        .accessibilityLabel("Tier \(tier), \(track == .premium ? "premium" : "free"), \(r.title), \(stateText(r.state))")
        .accessibilityAddTraits(.isButton)
    }

    private func stateText(_ s: NodeState) -> String {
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
