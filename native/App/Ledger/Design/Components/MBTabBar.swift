import SwiftUI

enum MBTabBarMetrics {
    static let barHeight: CGFloat = 64
    static let height: CGFloat = barHeight + MBOrb.raise + 8
}

struct MBTabBar<Center: View>: View {
    let left: [AppTab]
    let right: [AppTab]
    let selection: AppTab
    let badges: [AppTab: Int]
    let locked: Set<AppTab>
    let onSelect: (AppTab) -> Void
    let onReselect: (AppTab) -> Void
    let center: Center

    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var type

    init(left: [AppTab], right: [AppTab], selection: AppTab, badges: [AppTab: Int], locked: Set<AppTab>,
         onSelect: @escaping (AppTab) -> Void, onReselect: @escaping (AppTab) -> Void, @ViewBuilder center: () -> Center) {
        self.left = left
        self.right = right
        self.selection = selection
        self.badges = badges
        self.locked = locked
        self.onSelect = onSelect
        self.onReselect = onReselect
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
        .background {
            ZStack {
                shape.fill(MB.tabBarFill)
                shape.fill(MB.glassPanelSheen)
            }
        }
        .overlay { shape.strokeBorder(MB.glassPanelRim, lineWidth: MB.Stroke.hair).allowsHitTesting(false) }
        .overlay(alignment: .top) {
            center.offset(y: -MBOrb.raise)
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
        let tint: Color = isLocked ? MB.inkSoft : (on ? MB.brassHi : MB.ink)
        Button {
            tap(tab, selected: on, isLocked: isLocked)
        } label: {
            VStack(spacing: 3) {
                MBIconView(isLocked ? .lock : tab.mbIcon, size: 22, color: tint)
                    .symbolEffect(.bounce, value: motion.reduceMotion ? 0 : count)
                    .symbolEffect(.bounce, value: motion.reduceMotion || tab != .custom ? 0 : MBRewardFlight.shared.storeLandings)
                    .frame(width: 22, height: 22)
                    .overlay(alignment: .top) {
                        if count > 0 && type.isAccessibilitySize {
                            Circle().fill(MB.loss).frame(width: 10, height: 10).offset(x: 12, y: -2)
                        } else if count > 0 {
                            MBBadge(count: count).offset(x: 14, y: -2)
                        }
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
