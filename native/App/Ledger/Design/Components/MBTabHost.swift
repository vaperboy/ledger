import SwiftUI

private struct MBTabActiveKey: EnvironmentKey {
    static let defaultValue = true
}

private struct MBTabTopTapKey: EnvironmentKey {
    static let defaultValue = 0
}

private struct MBTabBarTopKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var mbTabActive: Bool {
        get { self[MBTabActiveKey.self] }
        set { self[MBTabActiveKey.self] = newValue }
    }

    var mbTabTopTap: Int {
        get { self[MBTabTopTapKey.self] }
        set { self[MBTabTopTapKey.self] = newValue }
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
            .mask { MBTabFadeMask(barTop: barTop) }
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

    static func lane(of tab: AppTab, current: AppTab) -> CGFloat { min(1, max(-1, shift(of: tab, current: current))) }
}

enum MBTabFade {
    static let ramp: CGFloat = 14

    static func clearPoint(barTop: CGFloat) -> CGFloat { barTop + MBOrb.raise + MBTabBarMetrics.barHeight / 2 }

    static func solidPoint(barTop: CGFloat) -> CGFloat { barTop - ramp }

    static func locations(barTop: CGFloat, originY: CGFloat, height: CGFloat) -> (solid: CGFloat, clear: CGFloat) {
        guard height > 0 else { return (1, 1) }
        let solid: CGFloat = min(max((solidPoint(barTop: barTop) - originY) / height, 0), 1)
        let clear: CGFloat = min(max((clearPoint(barTop: barTop) - originY) / height, solid), 1)
        return (solid, clear)
    }
}

private struct MBTabFadeMask: View {
    let barTop: CGFloat?

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            let frame: CGRect = proxy.frame(in: .global)
            let stops: (solid: CGFloat, clear: CGFloat) = barTop.map { MBTabFade.locations(barTop: $0, originY: frame.minY, height: frame.height) } ?? (1, 1)
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: stops.solid), .init(color: .clear, location: stops.clear), .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

struct MBTabHost<Content: View>: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    @State private var visited: Set<AppTab> = []
    @State private var travelling: Set<AppTab> = []
    @State private var ticket = 0

    let content: (AppTab) -> Content

    init(@ViewBuilder content: @escaping (AppTab) -> Content) {
        self.content = content
    }

    private var slides: Bool { !motion.reduceMotion && !TestHooks.shared.calm }

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases.filter { visited.contains($0) || $0 == store.tab }) { (tab: AppTab) in
                let active = tab == store.tab
                let shown = active || (slides && travelling.contains(tab))
                let lane: CGFloat = slides ? MBTabOrder.lane(of: tab, current: store.tab) : 0
                content(tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(shown ? 1 : 0)
                    .animation(slides ? nil : MBMotion.fade, value: shown)
                    .visualEffect { (view, proxy) in
                        view.offset(x: lane * proxy.size.width)
                    }
                    .animation(slides ? MBMotion.tabContent : nil, value: store.tab)
                    .environment(\.mbTabActive, active)
                    .environment(\.mbTabTopTap, store.topTap(tab))
                    .environment(\.mbAmbient, active ? MBAmbient.shared : MBAmbient.parked)
                    .mbTabLive()
                    .transformPreference(CoachAnchorKey.self) { (value: inout [CoachStop: Anchor<CGRect>]) in
                        if !active { value = [:] }
                    }
                    .zIndex(active ? 1 : 0)
            }
        }
        .mask { Rectangle().ignoresSafeArea() }
        .background(MB.ground.ignoresSafeArea())
        .onAppear {
            visited.insert(store.tab)
            TabSwitchTimer.end(store.tab)
        }
        .onChange(of: store.tab) { (old: AppTab, new: AppTab) in
            visited.insert(new)
            travelling.insert(old)
            ticket += 1
            let mine: Int = ticket
            Task { @MainActor in
                await MBMotion.sleep(MBMotion.slideSeconds)
                if mine == ticket { travelling = [] }
            }
            DispatchQueue.main.async { TabSwitchTimer.end(new) }
        }
    }
}
