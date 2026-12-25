import SwiftUI
import GameCore
import Simulation

struct GoalRowFrame<Lead: View, Rewards: View, Action: View>: View {
    let title: String
    var titleDim: Bool = false
    var detail: String = ""
    var fraction: Double? = nil
    @ViewBuilder var lead: () -> Lead
    @ViewBuilder var rewards: () -> Rewards
    @ViewBuilder var action: () -> Action
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            lead().frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    words
                    action()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                words
                action()
            }
        }
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.name, color: titleDim ? MB.inkSoft : MB.ink).fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty {
                Text(detail).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            }
            if let fraction { MBProgressBar(fraction: fraction, tint: MB.brass, height: 4) }
            rewards()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GoalLeadWell: View {
    let icon: MBIcon
    let color: Color
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: palette.isPhone ? MBPhoneGlass.iconWellRadius : MB.Radius.thumb, style: .continuous)
                .fill(palette.isPhone ? accent.color.opacity(MBPhoneGlass.iconWell) : palette.onPage(MB.well))
            MBIconView(icon, size: 18, color: color)
        }
        .accessibilityHidden(true)
    }
}

struct GoalPaidRow: View {
    let claim: RewardClaim
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var burst = false

    var body: some View {
        HStack(spacing: MB.Space.m) {
            ZStack {
                if !reduceMotion {
                    Circle().strokeBorder(MBInk(MB.brassHi), lineWidth: MB.Stroke.rim)
                        .scaleEffect(burst ? 1.45 : 0.5)
                        .opacity(burst ? 0 : 1)
                }
                RewardPicture(item: claim.item ?? .missionPrize(xp: claim.xp, gold: claim.gold), size: 56)
                    .scaleEffect(burst || reduceMotion ? 1 : 0.3)
            }
            .frame(width: 76, height: 76)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(spacing: MB.Space.s) {
                    MBIconView(.check, size: 16, color: MB.gain)
                    Text("Paid").mbText(.name, color: MB.gain)
                }
                HStack(spacing: MB.Space.m) {
                    if claim.xp > 0 { MBCountText(value: Double(claim.xp), format: { (v: Double) -> String in "+\(Int(v.rounded())) XP" }).mbText(.cardFigure, color: MB.ink) }
                    if claim.gold > 0 { MBCountText(value: Double(claim.gold), format: { (v: Double) -> String in "+\(Int(v.rounded())) gold" }).mbText(.cardFigure, color: MB.brass) }
                }
                if claim.xp == 0, claim.gold == 0 { Text(claim.title).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                if let item = claim.item {
                    Button("Use now") { store.showReward(item) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .mbSuccessPulse(claim.id)
        .accessibilityElement(children: .combine)
        .onAppear { withAnimation(MBMotion.reward) { burst = true } }
    }
}

struct GoalCard<Centre: View, Rewards: View, Action: View>: View {
    let title: String
    var titleDim: Bool = false
    var detail: String = ""
    var fraction: Double = 0
    var done: Bool = false
    var ready: Bool = false
    @ViewBuilder var centre: () -> Centre
    @ViewBuilder var rewards: () -> Rewards
    @ViewBuilder var action: () -> Action
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.l))
        VStack(alignment: .leading, spacing: MB.Space.m) {
            layout {
                GoalRing(fraction: fraction, done: done, centre: centre)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(title).mbText(.name, color: titleDim ? MB.inkSoft : MB.ink).fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty {
                        Text(detail).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                    }
                    rewards()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            action()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay {
            RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                .strokeBorder(MBInk(MB.brassHi), lineWidth: MB.Stroke.rim)
                .opacity(ready ? 1 : 0)
                .allowsHitTesting(false)
        }
    }
}

struct GoalFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue()) { (_, new: CGRect) -> CGRect in new } }
}

extension View {
    func reportsGoalFrame(_ id: String) -> some View {
        background {
            GeometryReader { (g: GeometryProxy) in
                Color.clear.preference(key: GoalFrames.self, value: [id: g.frame(in: .global)])
            }
        }
    }
}

struct MissionRow: View {
    @Environment(GameStore.self) var store
    let summary: MissionCardSummary
    let folded: FoldedClaim?
    let flash: Bool
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void
    @State private var frame: CGRect = .zero

    var body: some View {
        Group {
            if let f = folded { GoalPaidRow(claim: f.claim) } else { row }
        }
        .animation(MBMotion.enter, value: folded != nil)
        .mbEdgeFlash(flash ? MB.brassHi : nil, radius: MB.Radius.control)
        .id(summary.id)
    }

    private var row: some View {
        GoalCard(title: summary.title, titleDim: summary.done && !summary.ready, detail: progressWords,
                 fraction: summary.fraction, done: summary.done, ready: summary.ready) {
            RewardPicture(item: .missionPrize(xp: summary.xp, gold: summary.gold), size: 46)
        } rewards: {
            HStack(spacing: MB.Space.m) {
                RewardChip(item: .xp(summary.xp), text: "+\(summary.xp) XP", size: 22, opensPreview: false)
                if summary.gold > 0 { RewardChip(item: .gold(summary.gold), text: "+\(summary.gold) gold", size: 22, opensPreview: false) }
            }
            .reportsGoalFrame(summary.id)
        } action: {
            if summary.ready {
                Button("Claim") { claim() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityLabel("Claim " + summary.title)
                    .accessibilityIdentifier("claim-mission-" + summary.id)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var progressWords: String {
        if summary.done { return "Done" }
        return MissionCardSummary.words(progress: summary.progress, target: summary.target, money: summary.entry.money) { (v: Double) -> String in
            store.engine?.homeCurrency.amount(v) ?? Int(v).formatted()
        }
    }

    private func claim() {
        guard let c = store.claimMission(summary.entry) else { return }
        settle(summary.id, FoldedClaim(claim: c, line: nil), [c.id: GoalFrameBox.frames[summary.id] ?? .zero])
    }
}

enum GoalFrameBox {
    nonisolated(unsafe) static var frames: [String: CGRect] = [:]
}

struct LadderGoalRow: View {
    @Environment(GameStore.self) var store
    let line: GoalLineSummary
    let folded: FoldedClaim?
    let flash: Bool
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void

    private var opens: Bool { !line.link.isEmpty && line.claim == nil }

    var body: some View {
        Group {
            if let f = folded { GoalPaidRow(claim: f.claim) } else { row }
        }
        .animation(MBMotion.enter, value: folded != nil)
        .mbEdgeFlash(flash ? MB.brassHi : nil, radius: MB.Radius.control)
        .id(line.id)
    }

    private var row: some View {
        let finished: Bool = line.done && line.claim == nil
        return GoalCard(title: line.title, titleDim: finished, detail: line.detail, done: line.done, ready: line.claim != nil) {
            if finished {
                MBIconView(.check, size: 26, color: MB.gain)
            } else if line.reward.isEmpty {
                MBIconView(.flag, size: 26, color: line.current ? MB.brass : MB.inkFaint)
            } else {
                RewardPicture(item: Unlockable.goalReward(line.reward), size: 46)
            }
        } rewards: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if !finished {
                    RewardChip(item: .xp(PlayerLevel.ladderXP), text: "+\(PlayerLevel.ladderXP) XP", size: 22, opensPreview: false)
                }
                if !line.reward.isEmpty {
                    Text(line.reward).mbText(.caption, color: MB.brass).fixedSize(horizontal: false, vertical: true)
                }
            }
            .reportsGoalFrame(line.id)
        } action: {
            if let c = line.claim {
                Button("Claim") { claim(c) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityLabel("Claim " + line.title)
                    .accessibilityIdentifier("claim-" + c.id)
            } else if opens {
                HStack {
                    Spacer(minLength: 0)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if opens { _ = store.openLadderLink(line.link) } }
    }

    private func claim(_ c: GoalClaims.Claimable) {
        guard let r = store.claimGoal(id: c.goalID) else { return }
        settle(line.id, FoldedClaim(claim: r, line: line), [r.id: GoalFrameBox.frames[line.id] ?? .zero])
    }
}
