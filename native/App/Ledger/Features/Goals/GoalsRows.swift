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

    var body: some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.check, size: 16, color: MB.gain)
            Text("Paid").mbText(.name, color: MB.gain)
            if claim.xp > 0 { MBCountText(value: Double(claim.xp), format: { (v: Double) -> String in "+\(Int(v.rounded())) XP" }).mbText(.smallFigure, color: MB.ink) }
            if claim.gold > 0 { MBCountText(value: Double(claim.gold), format: { (v: Double) -> String in "+\(Int(v.rounded())) gold" }).mbText(.smallFigure, color: MB.brass) }
            if claim.xp == 0, claim.gold == 0 { Text(claim.title).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: MB.Space.s)
            if let item = claim.item {
                Button("Use now") { store.showReward(item) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
            }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
        .mbSuccessPulse(claim.id)
        .accessibilityElement(children: .combine)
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

struct GoalCardList<Row: View>: View {
    let ids: [String]
    @ViewBuilder var row: (String) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(ids.enumerated()), id: \.element) { (i: Int, id: String) in
                if i > 0 { MBHairline() }
                row(id)
            }
        }
        .frame(maxWidth: .infinity)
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
        GoalRowFrame(title: summary.title, titleDim: summary.done && !summary.ready, detail: progressWords, fraction: summary.done ? nil : summary.fraction) {
            GoalLeadWell(icon: summary.done ? .check : .flag, color: summary.done ? MB.gain : MB.brass)
        } rewards: {
            HStack(spacing: MB.Space.m) {
                RewardChip(item: .xp(summary.xp), text: "+\(summary.xp) XP", size: 22, opensPreview: false)
                if summary.gold > 0 { RewardChip(item: .gold(summary.gold), text: "+\(summary.gold)", size: 22, opensPreview: false) }
            }
            .reportsGoalFrame(summary.id)
        } action: {
            if summary.ready {
                Button("Claim") { claim() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                    .accessibilityLabel("Claim " + summary.title)
                    .accessibilityIdentifier("claim-mission-" + summary.id)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var progressWords: String {
        if summary.done { return "Done" }
        let shown: Double = summary.progress.rounded(.down)
        let goal: Double = summary.target.rounded(.up)
        if summary.entry.money, let currency = store.engine?.homeCurrency { return currency.amount(shown) + " of " + currency.amount(goal) }
        return "\(Int(shown).formatted()) of \(Int(goal).formatted())"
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
        GoalRowFrame(title: line.title, titleDim: line.done && line.claim == nil, detail: line.detail) {
            if line.done && line.claim == nil {
                GoalLeadWell(icon: .check, color: MB.gain)
            } else if line.reward.isEmpty {
                GoalLeadWell(icon: .flag, color: line.current ? MB.brass : MB.inkFaint)
            } else {
                RewardThumb(item: Unlockable.goalReward(line.reward), size: 36, opensPreview: false, dimmed: false)
            }
        } rewards: {
            if !line.reward.isEmpty {
                Text(line.reward).mbText(.caption, color: MB.brass).fixedSize(horizontal: false, vertical: true)
                    .reportsGoalFrame(line.id)
            }
        } action: {
            if let c = line.claim {
                Button("Claim") { claim(c) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                    .accessibilityLabel("Claim " + line.title)
                    .accessibilityIdentifier("claim-" + c.id)
            } else if opens {
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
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
