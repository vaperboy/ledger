import SwiftUI

enum MBTabBarMetrics {
    static let barHeight: CGFloat = 56
    static let height: CGFloat = barHeight + MBOrb.raise + 8
}

private struct TabBadgeAnchorKey: PreferenceKey {
    static let defaultValue: [AppTab: TabBadgeAnchor] = [:]

    static func reduce(value: inout [AppTab: TabBadgeAnchor], nextValue: () -> [AppTab: TabBadgeAnchor]) {
        value.merge(nextValue()) { (_: TabBadgeAnchor, new: TabBadgeAnchor) -> TabBadgeAnchor in new }
    }
}

private struct TabBadgeAnchor {
    var bounds: Anchor<CGRect>
    var count: Int
}

struct MBTabBar<Center: View>: View {
    let left: [AppTab]
    let right: [AppTab]
    let selection: AppTab
    let badges: [AppTab: Int]
    let locked: Set<AppTab>
    let onSelect: (AppTab) -> Void
    let onReselect: (AppTab) -> Void
    let selectedTint: Color
    let center: Center

    @Namespace private var glide
    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var type

    init(left: [AppTab], right: [AppTab], selection: AppTab, badges: [AppTab: Int], locked: Set<AppTab>,
         onSelect: @escaping (AppTab) -> Void, onReselect: @escaping (AppTab) -> Void, selectedTint: Color = MB.brassHi, @ViewBuilder center: () -> Center) {
        self.left = left
        self.right = right
        self.selection = selection
        self.badges = badges
        self.locked = locked
        self.onSelect = onSelect
        self.onReselect = onReselect
        self.selectedTint = selectedTint
        self.center = center()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        HStack(spacing: 0) {
            side(left)
            Color.clear.frame(width: MBOrb.size + 12)
            side(right)
        }
        .padding(.horizontal, 6)
        .frame(height: MBTabBarMetrics.barHeight)
        .mbChromeGlass(shape, fallback: MB.tabBarFill)
        .overlay(alignment: .top) {
            center.offset(y: -MBOrb.raise)
        }
        .overlayPreferenceValue(TabBadgeAnchorKey.self) { (anchors: [AppTab: TabBadgeAnchor]) in
            GeometryReader { (proxy: GeometryProxy) in
                ForEach(anchors.keys.sorted { (a: AppTab, b: AppTab) -> Bool in a.rawValue < b.rawValue }) { (tab: AppTab) in
                    if let anchor = anchors[tab] {
                        let icon: CGRect = proxy[anchor.bounds]
                        cornerBadge(anchor.count)
                            .offset(x: icon.maxX - 6, y: icon.minY - 15)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .coachAnchor(.tabBar)
        .padding(.top, MBOrb.raise)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func side(_ tabs: [AppTab]) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs) { (tab: AppTab) in item(tab) }
            if tabs.count < 2 {
                ForEach(tabs.count..<2, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func item(_ tab: AppTab) -> some View {
        let on = tab == selection
        let isLocked = locked.contains(tab)
        let count = isLocked ? 0 : (badges[tab] ?? 0)
        let tint: Color = isLocked ? MB.inkSoft : (on ? selectedTint : MB.ink)
        Button {
            tap(tab, selected: on, isLocked: isLocked)
        } label: {
            VStack(spacing: 3) {
                MBIconView(isLocked ? .lock : tab.mbIcon, size: 22, color: tint)
                    .symbolEffect(.bounce, value: motion.reduceMotion ? 0 : count)
                    .symbolEffect(.bounce, value: motion.reduceMotion || tab != .custom ? 0 : MBRewardFlight.shared.storeLandings)
                    .frame(width: 22, height: 22)
                    .anchorPreference(key: TabBadgeAnchorKey.self, value: .bounds) { (bounds: Anchor<CGRect>) -> [AppTab: TabBadgeAnchor] in
                        count > 0 ? [tab: TabBadgeAnchor(bounds: bounds, count: count)] : [:]
                    }
                if !type.isAccessibilitySize {
                    Text(tab.title)
                        .mbText(.micro, color: tint)
                        .fontWeight(on ? .bold : nil)
                        .lineLimit(1)
                        .fixedSize()
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if on && !isLocked {
                    let shape = RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous)
                    shape.fill(MB.selectedTop).overlay(shape.strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair))
                        .padding(.vertical, 6)
                        .padding(.horizontal, 2)
                        .matchedGeometryEffect(id: "tab-glide", in: glide)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            if tab == .custom { MBRewardFlight.shared.storeTabFrame = frame }
        }
        .coachAnchor(tab == .custom ? CoachStop.customTab : CoachStop.tabItem(tab.rawValue))
        .accessibilityShowsLargeContentViewer {
            MBIconView(isLocked ? .lock : tab.mbIcon, size: 22, color: tint)
            Text(tab.title)
        }
        .accessibilityLabel(tab.title)
        .accessibilityValue(count > 0 ? "\(count) new" : "")
        .accessibilityHint(isLocked ? "Locked." : "")
        .accessibilityIdentifier("tab-\(tab.title)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func cornerBadge(_ count: Int) -> some View {
        if type.isAccessibilitySize {
            Circle().fill(MB.badge).frame(width: 10, height: 10).offset(y: 5)
        } else {
            MBBadge(count: count)
        }
    }

    private func tap(_ tab: AppTab, selected: Bool, isLocked: Bool) {
        if isLocked {
            onSelect(tab)
        } else if selected {
            MBHaptics.play(.tick)
            onReselect(tab)
        } else {
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { onSelect(tab) }
        }
    }
}
