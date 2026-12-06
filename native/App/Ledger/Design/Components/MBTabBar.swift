import SwiftUI

struct MBTabBar: View {
    static let height: CGFloat = 62 + 8

    let tabs: [AppTab]
    let selection: AppTab
    let badges: [AppTab: Int]
    let locked: Set<AppTab>
    let onSelect: (AppTab) -> Void
    let onReselect: (AppTab) -> Void

    @Namespace private var ns
    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var type

    init(tabs: [AppTab], selection: AppTab, badges: [AppTab: Int], locked: Set<AppTab>,
         onSelect: @escaping (AppTab) -> Void, onReselect: @escaping (AppTab) -> Void) {
        self.tabs = tabs
        self.selection = selection
        self.badges = badges
        self.locked = locked
        self.onSelect = onSelect
        self.onReselect = onReselect
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { (tab: AppTab) in
                item(tab)
            }
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 5)
        .frame(height: 62)
        .background(Capsule().fill(MB.cardTop))
        .overlay {
            Capsule().strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair).allowsHitTesting(false)
        }
        .overlay {
            Capsule()
                .strokeBorder(LinearGradient(colors: [MB.cardTopLight, .clear], startPoint: .topLeading, endPoint: .center),
                              lineWidth: MB.Stroke.hair)
                .padding(MB.Stroke.hair)
                .allowsHitTesting(false)
        }
        .coachAnchor(.tabBar)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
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
            .background {
                if on { pill }
            }
            .contentShape(Capsule())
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

    private var pill: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(MB.selectedTop)
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair)
            }
            .matchedGeometryEffect(id: "tabPill", in: ns)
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
