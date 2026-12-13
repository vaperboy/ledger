import SwiftUI
import GameCore
import Businesses
import Simulation

struct LadderPage: View {
    @Environment(GameStore.self) var store
    let summary: GoalsSummary
    let flash: String?
    let folded: [String: FoldedClaim]
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            level
            steps
            levels
        }
    }

    private var level: some View {
        let info: PlayerLevel.Info = summary.level
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Level \(info.level)").mbText(.cardTitle).monospacedDigit()
                Spacer(minLength: MB.Space.s)
                Text(summary.rank.title).mbText(.name, color: MB.brass)
            }
            MBProgressBar(fraction: info.progress, tint: MB.brass, height: 4)
            Text(info.xpForNext == 0 ? "You reached the highest level." : "\(info.xpIntoLevel.formatted()) of \(info.xpForNext.formatted()) XP to level \(info.level + 1)")
                .mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            Text(summary.rank.nextLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HomeNextUnlock(summary: summary.nextUnlock)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("goals-level")
    }

    @ViewBuilder private var steps: some View {
        let lines: [GoalLineSummary] = summary.ladder.filter { (l: GoalLineSummary) -> Bool in !(l.done && l.claim == nil) || folded[l.id] != nil }
        let ready: [GoalLineSummary] = summary.ladder.filter { (l: GoalLineSummary) -> Bool in l.claim != nil && folded[l.id] == nil }
        if !summary.ladder.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("First steps").mbText(.overline, color: MB.inkFaint)
                if !lines.isEmpty {
                    GoalCardList(ids: lines.map { (l: GoalLineSummary) -> String in l.id }) { (id: String) in
                        if let l = lines.first(where: { (x: GoalLineSummary) -> Bool in x.id == id }) {
                            LadderGoalRow(line: l, folded: folded[l.id], flash: flash == l.id, settle: settle)
                        }
                    }
                }
                if ready.count > 1 {
                    Button("Claim all \(ready.count)") { claimAll(ready) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("claim-all-steps")
                }
                let done: Int = summary.ladder.filter { (l: GoalLineSummary) -> Bool in l.done && l.claim == nil && folded[l.id] == nil }.count
                Text("\(done) of \(summary.ladder.count) first steps done").mbText(.caption, color: MB.inkSoft).monospacedDigit()
            }
            .animation(MBMotion.enter, value: lines.map { (l: GoalLineSummary) -> String in l.id })
        }
    }

    private func claimAll(_ ready: [GoalLineSummary]) {
        for l in ready {
            guard let c = l.claim, let r = store.claimGoal(id: c.goalID) else { continue }
            settle(l.id, FoldedClaim(claim: r, line: l), [r.id: GoalFrameBox.frames[l.id] ?? .zero])
        }
    }

    private var levels: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Levels").mbText(.overline, color: MB.inkFaint)
            LazyVStack(spacing: 0) {
                ForEach(1...PlayerLevel.maxLevel, id: \.self) { (n: Int) in
                    if n > 1 { MBHairline() }
                    LevelRow(level: n, current: summary.level.level)
                }
            }
            .mbCard()
        }
        .accessibilityIdentifier("level-ladder")
    }
}

private struct LevelRow: View {
    let level: Int
    let current: Int

    var body: some View {
        let reached: Bool = current >= level
        let here: Bool = current == level
        let unlocks: [LevelGates.Entry] = LevelGates.unlocks(atLevel: level)
        let reward: LevelRewards.Reward? = LevelRewards.reward(at: level)
        let outfit: GoldCosmetic? = reward?.outfit.flatMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
        let rank: PlayerRanks.Rank? = PlayerRanks.reached(atLevel: level)
        return HStack(alignment: .center, spacing: MB.Space.m) {
            ZStack {
                RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(here ? MB.brassWash : MB.well)
                    .overlay(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).strokeBorder(here ? MB.brass : Color.clear, lineWidth: MB.Stroke.hair))
                Text("\(level)").mbText(.rowFigure, color: here ? MB.brass : (reached ? MB.ink : MB.inkFaint)).monospacedDigit()
            }
            .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                if here { Text("You are here").mbText(.caption, color: MB.brass) }
                if let rank { Text("Rank: " + rank.title).mbText(.name, color: reached ? MB.brass : MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                ForEach(unlocks) { (u: LevelGates.Entry) in
                    Text(u.title).mbText(.name, color: reached ? MB.ink : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                if let outfit { Text(outfit.item.title + " outfit").mbText(.name, color: reached ? MB.ink : MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                if rank == nil, unlocks.isEmpty, outfit == nil {
                    Text(level == 1 ? "Where every game starts" : "Gold only").mbText(.caption, color: MB.inkSoft)
                } else if let first = unlocks.first, unlocks.count == 1, rank == nil, outfit == nil {
                    Text(first.gives.prefix(1).uppercased() + first.gives.dropFirst()).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let reward {
                RewardChip(item: .gold(reward.gold), text: "+\(reward.gold)", size: 22, dimmed: reached, opensPreview: false)
            }
            if reached && !here { MBIconView(.check, size: 14, color: MB.gain) }
        }
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
        .opacity(reached && !here ? 0.8 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("level-rung-\(level)")
    }
}
