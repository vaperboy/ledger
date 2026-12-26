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
            .accessibilityHidden(true, isEnabled: !active)
    }
}

@MainActor @Observable
final class MBScrollEdge {
    private(set) var passed = false

    func note(_ now: Bool) {
        if passed != now { passed = now }
    }
}

struct MBScrollEdgeReveal: ViewModifier {
    let edge: MBScrollEdge
    var shown: Double = 1

    func body(content: Content) -> some View {
        content
            .opacity(edge.passed ? shown : 0)
            .animation(MBMotion.fade, value: edge.passed)
    }
}

struct MBBarBackingKey: PreferenceKey {
    static let defaultValue: Color? = nil

    static func reduce(value: inout Color?, nextValue: () -> Color?) {
        value = nextValue() ?? value
    }
}

struct MBClearsTabBarModifier<Backdrop: View>: ViewModifier {
    let backdrop: Backdrop
    @Environment(\.mbTabBarTop) private var barTop
    @State private var frame: CGRect = .zero
    @State private var backing: Color?

    static func overlap(bottomEdge: CGFloat, barTop: CGFloat?) -> CGFloat {
        barTop.map { (top: CGFloat) -> CGFloat in bottomEdge > top ? bottomEdge - top + 8 : 0 } ?? 0
    }

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, Self.overlap(bottomEdge: frame.maxY, barTop: barTop))
            .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .global) } action: { (now: CGRect) in frame = now }
            .onPreferenceChange(MBBarBackingKey.self) { (color: Color?) in
                MainActor.assumeIsolated { backing = color }
            }
            .background(alignment: .bottom) {
                if let backing, let barTop {
                    backing
                        .frame(height: max(0, frame.maxY - MBTabFade.solidPoint(barTop: barTop)))
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            .background { backdrop }
            .overlay { fade }
    }

    @ViewBuilder private var fade: some View {
        if let barTop, frame.height > 0 {
            let strip: MBTabFade.Strip = MBTabFade.strip(barTop: barTop, originY: frame.minY)
            if let backing {
                MBTabFadeColour(colour: backing, strip: strip)
            } else {
                Color.clear
                    .overlay { backdrop }
                    .clipShape(MBBelow(top: strip.top))
                    .mask(alignment: .top) { MBTabFadeRamp(colour: .black, strip: strip) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    func mbClearsTabBar<Backdrop: View>(@ViewBuilder over backdrop: () -> Backdrop) -> some View {
        modifier(MBClearsTabBarModifier(backdrop: backdrop()))
    }

    func mbTabLive() -> some View { modifier(MBTabLiveModifier()) }
}

enum MBTabOrder {
    static let barOrder: [AppTab] = [.build, .group, .company, .phone, .custom]

    static func index(_ tab: AppTab) -> Int { barOrder.firstIndex(of: tab) ?? 0 }
}

enum MBTabFade {
    static let ramp: CGFloat = 8

    static func clearPoint(barTop: CGFloat) -> CGFloat { barTop }

    static func solidPoint(barTop: CGFloat) -> CGFloat { barTop - ramp }

    struct Strip: Equatable {
        var top: CGFloat
        var ramp: CGFloat
    }

    static func strip(barTop: CGFloat, originY: CGFloat) -> Strip {
        Strip(top: solidPoint(barTop: barTop) - originY, ramp: clearPoint(barTop: barTop) - solidPoint(barTop: barTop))
    }
}

struct MBBelow: Shape {
    static let slack: CGFloat = 2000

    var top: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - Self.slack, y: rect.minY + top, width: rect.width + Self.slack * 2, height: Self.slack))
    }
}

private struct MBTabFadeRamp: View {
    let colour: Color
    let strip: MBTabFade.Strip
    static let tail: CGFloat = 400

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [colour.opacity(0), colour], startPoint: .top, endPoint: .bottom)
                .frame(height: strip.ramp)
            colour.frame(height: Self.tail)
        }
        .offset(y: strip.top)
    }
}

private struct MBTabFadeColour: View {
    let colour: Color
    let strip: MBTabFade.Strip

    var body: some View {
        Color.clear
            .overlay(alignment: .top) { MBTabFadeRamp(colour: colour, strip: strip) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
        let dragged: Bool = travel.byFinger
        let turn: CGFloat = dragged ? min(1, abs(lane) * 2.2) : 0
        content
            .clipShape(MBTabStage(turn: turn, insets: insets))
            .visualEffect { (view, proxy) in
                view.offset(x: lane * (dragged ? proxy.size.width : MBTabStep.distance))
            }
            .opacity(shown ? (dragged ? 1 : MBTabStep.opacity(lane: lane, incoming: tab == travel.heading)) : 0)
            .animation(slides ? nil : MBMotion.fade, value: shown)
    }
}

enum MBTabStep {
    static let distance: CGFloat = 34
    static let goneAt: CGFloat = 0.75
    static let arrivesFrom: CGFloat = 0.15
    static let arrivesOver: CGFloat = 0.6

    static func opacity(lane: CGFloat, incoming: Bool) -> Double {
        let away: CGFloat = min(abs(lane), 1)
        return incoming ? eased((1 - away - arrivesFrom) / arrivesOver) : 1 - eased(away / goneAt)
    }

    private static func eased(_ value: CGFloat) -> Double {
        let t: CGFloat = min(max(value, 0), 1)
        return Double(t * t * (3 - 2 * t))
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
        let shrink: CGFloat = 0.025 * turn * turn * (3 - 2 * turn)
        return Path(roundedRect: page.insetBy(dx: page.width * shrink, dy: page.height * shrink), cornerRadius: MB.Radius.stage * 1.5 * turn, style: .continuous)
    }
}

private struct TabGround: View {
    let travel: TabTravel

    var body: some View {
        travel.blendedShades.behind.color.ignoresSafeArea()
    }
}

enum MBTabWarm {
    static let first: Double = 0.8
    static let next: Double = 0.4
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
            store.holdsLeftPages = slides
            TabSwitchTimer.end(store.tab)
        }
        .onDisappear {
            store.holdsLeftPages = false
            store.clearLeftPages()
        }
        .onChange(of: slides) { (_: Bool, now: Bool) in
            store.holdsLeftPages = now
            if !now { store.clearLeftPages() }
        }
        .onChange(of: store.tab) { (_: AppTab, new: AppTab) in
            if travel.heading != new { travel.follow(new, animated: slides) }
            DispatchQueue.main.async { TabSwitchTimer.end(new) }
        }
        .onChange(of: travel.moving) { (_: Bool, moving: Bool) in
            if !moving { store.clearLeftPages() }
        }
        .task(id: TabWarmKey(settled: travel.settled, mounted: travel.mounted.count, still: still)) {
            guard still, !TestHooks.shared.calm else { return }
            await MBMotion.sleep(travel.mounted.count > 1 ? MBTabWarm.next : MBTabWarm.first)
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
            .mbDepthFade(store.depth(tab))
            .mbZoomScope()
            .mbTabLive()
            .environment(\.mbTabActive, active)
            .environment(\.mbTabTopTap, store.topTap(tab))
            .environment(\.mbAmbient, active ? MBAmbient.shared : MBAmbient.parked)
            .transformPreference(CoachAnchorKey.self) { (value: inout [CoachStop: Anchor<CGRect>]) in
                if !active { value = [:] }
            }
            .modifier(TabPageMotion(tab: tab, travel: travel, slides: slides, active: active, insets: insets))
            .zIndex(tab == travel.heading ? 1 : 0)
    }
}
