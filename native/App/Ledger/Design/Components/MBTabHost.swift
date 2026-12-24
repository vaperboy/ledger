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

struct MBBarBackingKey: PreferenceKey {
    static let defaultValue: Color? = nil

    static func reduce(value: inout Color?, nextValue: () -> Color?) {
        value = nextValue() ?? value
    }
}

struct MBClearsTabBarModifier: ViewModifier {
    @Environment(\.mbTabBarTop) private var barTop
    @State private var bottomEdge: CGFloat = 0
    @State private var backing: Color?

    static func overlap(bottomEdge: CGFloat, barTop: CGFloat?) -> CGFloat {
        barTop.map { (top: CGFloat) -> CGFloat in bottomEdge > top ? bottomEdge - top + 8 : 0 } ?? 0
    }

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, Self.overlap(bottomEdge: bottomEdge, barTop: barTop))
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.frame(in: .global).maxY } action: { (y: CGFloat) in bottomEdge = y }
            .mask { MBTabFadeMask(barTop: barTop) }
            .onPreferenceChange(MBBarBackingKey.self) { (color: Color?) in
                MainActor.assumeIsolated { backing = color }
            }
            .background(alignment: .bottom) {
                if let backing, let barTop {
                    backing
                        .frame(height: max(0, bottomEdge - MBTabFade.solidPoint(barTop: barTop)))
                        .ignoresSafeArea(edges: .bottom)
                }
            }
    }
}

extension View {
    func mbClearsTabBar() -> some View { modifier(MBClearsTabBarModifier()) }

    func mbTabLive() -> some View { modifier(MBTabLiveModifier()) }
}

enum MBTabOrder {
    static let barOrder: [AppTab] = [.build, .group, .company, .phone, .custom]

    static func index(_ tab: AppTab) -> Int { barOrder.firstIndex(of: tab) ?? 0 }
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

private struct TabPageMotion: ViewModifier {
    let tab: AppTab
    let travel: TabTravel
    let slides: Bool
    let active: Bool
    let insets: EdgeInsets

    func body(content: Content) -> some View {
        let offset: Double? = slides ? travel.offset(of: tab) : (active ? 0 : nil)
        let shown: Bool = offset.map { (d: Double) -> Bool in abs(d) < 0.999 } ?? false
        let lane: CGFloat = shown ? CGFloat(offset ?? 0) : 0
        let turn: CGFloat = min(1, abs(lane) * 2.2)
        content
            .clipShape(MBTabStage(turn: turn, insets: insets))
            .visualEffect { (view, proxy) in
                view
                    .scaleEffect(1 - 0.05 * turn * turn * (3 - 2 * turn))
                    .offset(x: lane * proxy.size.width)
            }
            .opacity(shown ? 1 : 0)
            .animation(slides ? nil : MBMotion.fade, value: shown)
    }
}

struct MBTabStage: Shape {
    static let slack: CGFloat = 2000

    var turn: CGFloat
    var insets: EdgeInsets

    var animatableData: CGFloat {
        get { turn }
        set { turn = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard turn > 0 else { return Path(rect.insetBy(dx: -Self.slack, dy: -Self.slack)) }
        let page: CGRect = CGRect(x: rect.minX - insets.leading, y: rect.minY - insets.top,
                                  width: rect.width + insets.leading + insets.trailing, height: rect.height + insets.top + insets.bottom)
        return Path(roundedRect: page, cornerRadius: MB.Radius.stage * 1.5 * turn, style: .continuous)
    }
}

private struct TabGround: View {
    let travel: TabTravel

    var body: some View {
        travel.blendedShades.ground.color.ignoresSafeArea()
    }
}

private struct TabWarmKey: Equatable {
    var settled: AppTab
    var mounted: Int
    var still: Bool
}

struct MBTabHost<Content: View>: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion

    let travel: TabTravel
    let content: (AppTab) -> Content
    @State private var insets = EdgeInsets()

    init(travel: TabTravel, @ViewBuilder content: @escaping (AppTab) -> Content) {
        self.travel = travel
        self.content = content
    }

    private var slides: Bool { !motion.reduceMotion && !TestHooks.shared.calm }

    private var still: Bool {
        !travel.moving && !store.isAdvancing && !store.isDayTurning && !store.popupOpen
            && LaunchState.shared.phase == .done && !LaunchState.shared.menuOpen
    }

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases.filter { travel.mounted.contains($0) || $0 == store.tab }) { (tab: AppTab) in
                page(tab)
            }
        }
        .onGeometryChange(for: EdgeInsets.self) { (g: GeometryProxy) -> EdgeInsets in g.safeAreaInsets } action: { (now: EdgeInsets) in insets = now }
        .background { TabGround(travel: travel) }
        .onAppear {
            travel.rest(at: store.tab)
            TabSwitchTimer.end(store.tab)
        }
        .onChange(of: store.tab) { (_: AppTab, new: AppTab) in
            let quiet: Bool = store.quietTabSwitch
            store.quietTabSwitch = false
            if travel.settled != new || quiet { travel.follow(new, animated: slides && !quiet) }
            DispatchQueue.main.async { TabSwitchTimer.end(new) }
        }
        .task(id: TabWarmKey(settled: travel.settled, mounted: travel.mounted.count, still: still)) {
            guard still, !TestHooks.shared.calm else { return }
            await MBMotion.sleep(1.2)
            guard !Task.isCancelled, still, let next = travel.nextToWarm else { return }
            travel.mount(next)
        }
    }

    private func page(_ tab: AppTab) -> some View {
        let active: Bool = tab == store.tab
        let travel: TabTravel = travel
        return content(tab)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onPreferenceChange(TabPaletteKey.self) { (palette: TabPalette?) in
                MainActor.assumeIsolated { travel.setOverride(palette, for: tab) }
            }
            .environment(\.mbTabActive, active)
            .environment(\.mbTabTopTap, store.topTap(tab))
            .environment(\.mbAmbient, active ? MBAmbient.shared : MBAmbient.parked)
            .mbTabLive()
            .transformPreference(CoachAnchorKey.self) { (value: inout [CoachStop: Anchor<CGRect>]) in
                if !active { value = [:] }
            }
            .modifier(TabPageMotion(tab: tab, travel: travel, slides: slides, active: active, insets: insets))
            .zIndex(active ? 1 : 0)
    }
}
