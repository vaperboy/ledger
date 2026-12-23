import SwiftUI
import GameCore
import Businesses
import Simulation

extension GameStore {
    func levelOpen(_ f: LevelFeature) -> Bool { engine.map { (e: GameEngine) -> Bool in LevelGates.isOpen(f, e.state) } ?? true }

    func featureVisibility(_ f: LevelFeature) -> GateVisibility { engine.map { (e: GameEngine) -> GateVisibility in LevelGates.visibility(f, e.state) } ?? .open }

    func tellFeatureLocked(_ f: LevelFeature) {
        MBHaptics.play(.refuse)
        postSource(.locked(title: LevelGates.title(f) + " is locked", text: lockedText(f, LevelGates.lockLine(f))))
    }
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

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: tab) }, set: { store.setPath($0, for: tab) })) {
            root.companyRouteDestinations()
        }
    }

    @ViewBuilder private var root: some View {
        if tab == .group {
            MBScroll {
                LevelLockCard(feature: .group)
                if store.engine.map({ (e: GameEngine) -> Bool in FeatureUnlocks.canStartCompany(e.state) }) ?? false {
                    Text("Group shows all your companies as one, with their structure. You do not need it to grow: start your next company here now, and it runs from Home until Group opens.")
                        .mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("group-locked-start-note")
                    GroupAddMenu(onPick: { (d: GroupAddDestination) in if let route = d.route { store.push(route) } }, only: [.newCompany])
                }
            }
            .mbScreen(title: LevelGates.title(.group), subtitle: "Not open yet", showsBack: false)
            .accessibilityIdentifier("tab-locked")
        } else if let feature = tab.feature {
            LevelLockScreen(feature: feature).accessibilityIdentifier("tab-locked")
        }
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
