import SwiftUI
import GameCore
import Businesses
import Simulation

extension GameStore {
    func levelOpen(_ f: LevelFeature) -> Bool { engine.map { (e: GameEngine) -> Bool in LevelGates.isOpen(f, e.state) } ?? true }
}

struct LockedFeatureSummary: ScreenSummary {
    var title: String
    var requirement: String
    var progress: Double
    var progressText: String

    static func make(_ f: LevelFeature, _ s: GameState) -> LockedFeatureSummary {
        let p: LevelGates.Progress = LevelGates.progress(f, s)
        return LockedFeatureSummary(
            title: LevelGates.title(f),
            requirement: "Unlocks at level \(LevelGates.level(f)). Lets you \(LevelGates.gives(f)).",
            progress: p.fraction,
            progressText: "Level \(PlayerLevel.info(s).level) of \(LevelGates.level(f)) · \(p.xpToGo) XP to go"
        )
    }

    static func gate(_ item: UnlockRoadmapItem) -> LockedFeatureSummary {
        LockedFeatureSummary(
            title: item.title,
            requirement: item.condition,
            progress: item.progress,
            progressText: "\(Int((item.progress * 100).rounded()))% of the way"
        )
    }
}

struct LevelLockCard: View {
    @Environment(GameStore.self) var store
    var feature: LevelFeature
    @State private var summary: LockedFeatureSummary?

    var body: some View {
        Group {
            if let s = summary {
                MBLockedCard(title: s.title, requirement: s.requirement, progress: s.progress, progressText: s.progressText)
            } else {
                MBSkeletonCard(kind: .half)
            }
        }
        .accessibilityIdentifier("level-lock-\(feature.rawValue)")
        .task(id: store.revision) { refresh() }
    }

    private func refresh() {
        guard let s = store.engine?.state else { return }
        let next: LockedFeatureSummary = LockedFeatureSummary.make(feature, s)
        if next != summary { summary = next }
    }
}

struct LevelLockScreen: View {
    var feature: LevelFeature

    var body: some View {
        MBScroll {
            LevelLockCard(feature: feature)
        }
        .mbScreen(title: LevelGates.title(feature), subtitle: "Not open yet", showsBack: true)
    }
}

struct LevelGuard<Content: View>: View {
    @Environment(GameStore.self) var store
    var feature: LevelFeature
    @ViewBuilder var content: () -> Content

    var body: some View {
        if store.levelOpen(feature) { content() } else { LevelLockScreen(feature: feature) }
    }
}

struct LockedTabScreen: View {
    @Environment(GameStore.self) var store
    let tab: AppTab
    @State private var summary: LockedFeatureSummary?

    var body: some View {
        MBScroll {
            if let s = summary {
                MBLockedCard(title: s.title, requirement: s.requirement, progress: s.progress, progressText: s.progressText)
                    .accessibilityIdentifier("tab-locked")
            } else {
                MBSkeletonCard(kind: .half)
            }
        }
        .mbScreen(title: tab.title)
        .task(id: store.revision) { refresh() }
    }

    private func refresh() {
        guard let e = store.engine else { return }
        let s: GameState = e.state
        let next: LockedFeatureSummary
        if !LevelGates.isOpen(.ventures, s) {
            next = LockedFeatureSummary.make(.ventures, s)
        } else if let item = e.unlockRoadmap().first(where: { (i: UnlockRoadmapItem) -> Bool in i.id == "gate." + Gate.ventures.rawValue }) {
            next = LockedFeatureSummary.gate(item)
        } else {
            next = LockedFeatureSummary(title: tab.title, requirement: store.tabLockReason(tab) ?? "Not open yet", progress: 0, progressText: "")
        }
        if next != summary { summary = next }
    }
}

struct HomeNextUnlock: View {
    var summary: LockedFeatureSummary?

    var body: some View {
        if let summary {
            HStack(spacing: MB.Space.s) {
                MBIconView(.lock, size: MB.Icon.s, color: MB.inkFaint)
                Text("Next: \(summary.title)").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.xs)
                MBRingGauge(value: summary.progress, label: "Progress to \(summary.title)", tone: .brass, size: .s28)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("home-next-unlock")
        }
    }
}
