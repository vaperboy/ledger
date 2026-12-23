import SwiftUI
import GameCore
import Businesses
import Simulation

struct LadderPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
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
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.l))
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            layout {
                MBRingGauge(value: info.progress, label: "Level progress", tone: .brass, size: .s64)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Level \(info.level)").mbText(.cardTitle).monospacedDigit()
                    Text(summary.rank.title).mbText(.name, color: MB.brass)
                    Text(summary.xpLine).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                if !lines.isEmpty {
                    MBCardSection("First steps") {
                        GoalCardList(ids: lines.map { (l: GoalLineSummary) -> String in l.id }) { (id: String) in
                            if let l = lines.first(where: { (x: GoalLineSummary) -> Bool in x.id == id }) {
                                LadderGoalRow(line: l, folded: folded[l.id], flash: flash == l.id, settle: settle)
                            }
                        }
                    }
                }
                if ready.count > 1 {
                    Button("Claim all \(ready.count)") { claimAll(ready) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("claim-all-steps")
                }
                GoalsFinishedCard(lines: summary.ladder.filter { (l: GoalLineSummary) -> Bool in l.done && l.claim == nil && folded[l.id] == nil },
                                  total: summary.ladder.count)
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
        MBCardSection("Levels") {
            LazyVStack(spacing: 0) {
                ForEach(1...PlayerLevel.maxLevel, id: \.self) { (n: Int) in
                    if n > 1 { MBHairline() }
                    LevelRow(level: n, current: summary.level.level)
                }
            }
        }
        .accessibilityIdentifier("level-ladder")
    }
}

private struct LevelRow: View {
    @Environment(\.mbPalette) private var palette
    let level: Int
    let current: Int
    @Environment(\.mbAccent) private var accent
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let reached: Bool = current >= level
        let here: Bool = current == level
        let unlocks: [LevelGates.Entry] = LevelGates.unlocks(atLevel: level)
        let reward: LevelRewards.Reward? = LevelRewards.reward(at: level)
        let outfit: GoldCosmetic? = reward?.outfit.flatMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
        let rank: PlayerRanks.Rank? = PlayerRanks.reached(atLevel: level)
        let looks: [String] = LevelRewards.skins(at: level).map { LevelRewards.skinName($0) } + LevelRewards.cards(at: level).map { $0.name + " card" }
        return HStack(alignment: .center, spacing: MB.Space.m) {
            ZStack {
                RoundedRectangle(cornerRadius: MBPhoneGlass.iconWellRadius, style: .continuous).fill(here ? accent.color.opacity(MBPhoneGlass.selected) : palette.well)
                    .overlay(RoundedRectangle(cornerRadius: MBPhoneGlass.iconWellRadius, style: .continuous).strokeBorder(here ? accent.color : Color.clear, lineWidth: MB.Stroke.hair))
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
                ForEach(looks, id: \.self) { (name: String) in Text(name).mbText(.name, color: reached ? MB.ink : MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                if type.isAccessibilitySize, let reward {
                    RewardChip(item: .gold(reward.gold), text: "+\(reward.gold)", size: 22, dimmed: reached, opensPreview: false)
                }
                if rank == nil, unlocks.isEmpty, outfit == nil, looks.isEmpty {
                    Text(level == 1 ? "Where every game starts" : "Gold only").mbText(.caption, color: MB.inkSoft)
                } else if let first = unlocks.first, unlocks.count == 1, rank == nil, outfit == nil, looks.isEmpty {
                    Text(first.gives.prefix(1).uppercased() + first.gives.dropFirst()).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize, let reward {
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
