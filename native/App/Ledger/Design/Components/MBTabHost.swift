import SwiftUI

private struct MBTabActiveKey: EnvironmentKey {
    static let defaultValue = true
}

private struct MBTabBarTopKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var mbTabActive: Bool {
        get { self[MBTabActiveKey.self] }
        set { self[MBTabActiveKey.self] = newValue }
    }

    var mbTabBarTop: CGFloat? {
        get { self[MBTabBarTopKey.self] }
        set { self[MBTabBarTopKey.self] = newValue }
    }
}

struct MBTabLiveModifier: ViewModifier {
    @Environment(\.mbTabActive) private var active

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
    }
}

struct MBClearsTabBarModifier: ViewModifier {
    @Environment(\.mbTabBarTop) private var barTop
    @State private var bottomEdge: CGFloat = 0

    static func overlap(bottomEdge: CGFloat, barTop: CGFloat?) -> CGFloat {
        barTop.map { (top: CGFloat) -> CGFloat in bottomEdge > top ? bottomEdge - top + 8 : 0 } ?? 0
    }

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, Self.overlap(bottomEdge: bottomEdge, barTop: barTop))
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.frame(in: .global).maxY } action: { (y: CGFloat) in bottomEdge = y }
    }
}

extension View {
    func mbClearsTabBar() -> some View { modifier(MBClearsTabBarModifier()) }

    func mbTabLive() -> some View { modifier(MBTabLiveModifier()) }
}

enum MBTabOrder {
    static let barOrder: [AppTab] = [.build, .group, .company, .phone, .custom]

    static func index(_ tab: AppTab) -> Int { barOrder.firstIndex(of: tab) ?? 0 }

    static func shift(of tab: AppTab, current: AppTab) -> CGFloat { CGFloat(index(tab) - index(current)) }
}

struct MBTabHost<Content: View>: View {
    @Environment(GameStore.self) var store
    @State private var visited: Set<AppTab> = []

    let content: (AppTab) -> Content

    init(@ViewBuilder content: @escaping (AppTab) -> Content) {
        self.content = content
    }

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases.filter { visited.contains($0) || $0 == store.tab }) { (tab: AppTab) in
                let active = tab == store.tab
                content(tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(active ? 1 : 0)
                    .visualEffect { (view, proxy) in
                        view.offset(x: active ? 0 : -proxy.size.width * 2)
                    }
                    .environment(\.mbTabActive, active)
                    .mbTabLive()
                    .transformPreference(CoachAnchorKey.self) { (value: inout [CoachStop: Anchor<CGRect>]) in
                        if !active { value = [:] }
                    }
                    .zIndex(active ? 1 : 0)
            }
        }
        .background(MB.ground.ignoresSafeArea())
        .onAppear {
            visited.insert(store.tab)
            TabSwitchTimer.end(store.tab)
        }
        .onChange(of: store.tab) { (_: AppTab, new: AppTab) in
            visited.insert(new)
            DispatchQueue.main.async { TabSwitchTimer.end(new) }
        }
    }
}
