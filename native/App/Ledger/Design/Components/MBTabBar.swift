import SwiftUI

enum MBTabBarMetrics {
    static let barHeight: CGFloat = 56
    static let height: CGFloat = barHeight + MBOrb.raise + 8
    static let margin: CGFloat = 12
    static let inset: CGFloat = 6
    static let midline: CGFloat = MBOrb.raise + barHeight / 2
    static let icon: CGFloat = 22
    static let labelGap: CGFloat = 3
    static let labelDrop: CGFloat = (icon + labelGap) / 2

    static func slot(width: CGFloat) -> CGFloat { max(0, width - 2 * (margin + inset)) / CGFloat(MBTabOrder.barOrder.count) }

    static func center(of tab: AppTab, width: CGFloat) -> CGFloat {
        margin + inset + slot(width: width) * (CGFloat(MBTabOrder.index(tab)) + 0.5)
    }
}

struct TabHomeState: Equatable {
    var atHome: Bool = false
    var rootHome: Bool = true
    var running: Bool = false
    var over: Bool = false
    var held: Bool = false
    var title: String = "Next day"
    var short: String = "Next day"
    var detail: String = ""
    var day: Int = 1
    var dial: Double = 0
    var badge: Int = 0
}

struct TabDrop: Equatable {
    static let tail: Double = 34
    static let squash: Double = 0.16

    var x: Double
    var width: Double
    var height: Double

    static func make(at finger: Double, raised: Double, velocity: Double, reduceMotion: Bool) -> TabDrop {
        let pace: Double = reduceMotion ? 0 : min(1, max(-1, velocity * MBMotion.tabStretchPerSpeed))
        let disc: Double = 50 + 4 * raised
        let pulled: Double = tail * (1 - 0.5 * raised)
        let width: Double = 58 * (1 - raised) + disc * raised + abs(pace) * pulled
        let height: Double = (44 * (1 - raised) + disc * raised) * (1 - abs(pace) * squash)
        return TabDrop(x: finger - pace * pulled / 2, width: width, height: height)
    }
}

struct TabBarShape: View {
    let width: CGFloat
    let drop: TabDrop
    let raised: Double
    let shades: TabShades

    var body: some View {
        let y: Double = Double(MBTabBarMetrics.midline) - Double(MBOrb.raise) * raised
        ZStack {
            plate
            Ellipse()
                .fill(EllipticalGradient(colors: [shades.accent.color.opacity(0.55), shades.accent.color.opacity(0)]))
                .frame(width: drop.width + 30, height: drop.height + 30)
                .position(x: drop.x, y: y + 4)
            Capsule()
                .fill(LinearGradient(colors: [shades.accent.mix(.white, 0.2).color, shades.accent.mix(.black, 0.04).color], startPoint: .top, endPoint: .bottom))
                .frame(width: drop.width, height: drop.height)
                .position(x: drop.x, y: y)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var plate: some View {
        let light: Bool = shades.isLight
        let wide: CGFloat = max(0, width - 2 * MBTabBarMetrics.margin)
        return ZStack {
            Capsule().fill(Color.black)
                .shadow(color: Color.black.opacity(light ? 0.16 : 0.42), radius: 10, y: 8)
            Capsule()
                .fill(LinearGradient(colors: [shades.bar.mix(.white, light ? 0 : 0.08).color, shades.bar.color], startPoint: .top, endPoint: .bottom))
            Capsule().strokeBorder((light ? Color.black : Color.white).opacity(light ? 0.08 : 0.14), lineWidth: MB.Stroke.hair)
        }
        .frame(width: wide, height: MBTabBarMetrics.barHeight)
        .opacity(1 - 0.12 * shades.open)
        .position(x: width / 2, y: MBTabBarMetrics.midline)
    }
}

struct MBTabBar: View {
    let travel: TabTravel
    let tabs: [AppTab]
    let selection: AppTab
    let badges: [AppTab: Int]
    let locked: Set<AppTab>
    let home: TabHomeState
    let onTap: (AppTab) -> Void
    let onNextDay: () -> Void
    let onRelease: () -> Void

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            MBTabBarStage(width: proxy.size.width, travel: travel, tabs: tabs, selection: selection, badges: badges, locked: locked,
                          home: home, onTap: onTap, onNextDay: onNextDay, onRelease: onRelease)
        }
        .frame(height: MBTabBarMetrics.height)
        .coachAnchor(.tabBar)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

private struct MBTabBarStage: View {
    let width: CGFloat
    let travel: TabTravel
    let tabs: [AppTab]
    let selection: AppTab
    let badges: [AppTab: Int]
    let locked: Set<AppTab>
    let home: TabHomeState
    let onTap: (AppTab) -> Void
    let onNextDay: () -> Void
    let onRelease: () -> Void

    @Environment(\.mbMotion) private var motion

    private var centers: [Double] {
        tabs.map { (t: AppTab) -> Double in Double(MBTabBarMetrics.center(of: t, width: width)) }
    }

    private var raised: Double {
        guard home.rootHome else { return 0 }
        let homeAt: Int = tabs.firstIndex(of: .company) ?? 0
        let near: Double = min(max(1 - abs(travel.position - Double(homeAt)), 0), 1)
        return near * near * (3 - 2 * near)
    }

    var body: some View {
        let shades: TabShades = travel.blendedShades
        let position: Double = travel.position
        let stops: [Double] = centers
        let up: Double = raised
        let drop: TabDrop = TabDrop.make(at: TabTrack.x(position: position, centers: stops), raised: up,
                                         velocity: travel.velocity, reduceMotion: motion.reduceMotion)
        let near: Int = min(max(Int(position.rounded()), 0), tabs.count - 1)
        ZStack {
            TabBarShape(width: width, drop: drop, raised: up, shades: shades)
            ForEach(Array(tabs.enumerated()), id: \.element) { (i: Int, tab: AppTab) in
                slot(tab, lit: i == near, raised: up, shades: shades)
            }
        }
        .frame(width: width, height: MBTabBarMetrics.height)
        .background { TabBarGround(shades: shades) }
        .modifier(TabBarPull(travel: travel, centers: stops, onRelease: onRelease))
        .animation(MBMotion.pill, value: home.rootHome)
    }

    private func slot(_ tab: AppTab, lit: Bool, raised: Double, shades: TabShades) -> TabBarSlot {
        TabBarSlot(tab: tab, width: width, raised: raised, lit: lit, selected: tab == selection, locked: locked.contains(tab),
                   waiting: badges[tab] ?? 0, home: home, shades: shades, onTap: onTap, onNextDay: onNextDay)
    }
}

private struct TabBarGround: View {
    let shades: TabShades

    var body: some View {
        let ground: Color = shades.floor.color
        LinearGradient(stops: [.init(color: ground.opacity(0), location: 0), .init(color: ground.opacity(0.85), location: 0.62), .init(color: ground, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .opacity(1 - shades.open)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
    }
}

private struct TabBarPull: ViewModifier {
    let travel: TabTravel
    let centers: [Double]
    let onRelease: () -> Void

    @GestureState private var touching = false

    func body(content: Content) -> some View {
        content
            .coordinateSpace(.named("tabbar"))
            .highPriorityGesture(pull)
            .onChange(of: touching) { (_: Bool, now: Bool) in
                if !now && travel.dragging { onRelease() }
            }
    }

    private var pull: some Gesture {
        DragGesture(minimumDistance: 7, coordinateSpace: .named("tabbar"))
            .updating($touching) { (_: DragGesture.Value, state: inout Bool, _: inout Transaction) in state = true }
            .onChanged { (value: DragGesture.Value) in
                let finger: Double = TabTrack.position(x: Double(value.location.x), centers: centers)
                if !travel.dragging { travel.beginDrag(finger: finger) }
                travel.drag(finger: finger, time: value.time.timeIntervalSinceReferenceDate)
            }
            .onEnded { (_: DragGesture.Value) in onRelease() }
    }
}

private struct TabBarSlot: View {
    let tab: AppTab
    let width: CGFloat
    let raised: Double
    let lit: Bool
    let selected: Bool
    let locked: Bool
    let waiting: Int
    let home: TabHomeState
    let shades: TabShades
    let onTap: (AppTab) -> Void
    let onNextDay: () -> Void

    var body: some View {
        if tab == .company {
            TabHomeButton(width: width, raised: raised, lit: lit, selected: selected, home: home, shades: shades, onTap: onTap, onNextDay: onNextDay)
        } else {
            TabBarButton(tab: tab, width: width, lit: lit, selected: selected, locked: locked, count: locked ? 0 : waiting, shades: shades, onTap: onTap)
        }
    }
}

private struct TabBarButton: View {
    let tab: AppTab
    let width: CGFloat
    let lit: Bool
    let selected: Bool
    let locked: Bool
    let count: Int
    let shades: TabShades
    let onTap: (AppTab) -> Void

    private var icon: MBIcon { locked ? .lock : tab.mbIcon }

    var body: some View {
        Button {
            onTap(tab)
        } label: {
            TabBarButtonFace(tab: tab, icon: icon, count: count, width: width, lit: lit, tint: lit ? shades.accentInk.color : shades.ink.color)
        }
        .buttonStyle(MBScalePressStyle())
        .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .global) } action: { (frame: CGRect) in
            if tab == .custom { MBRewardFlight.shared.storeTabFrame = frame }
        }
        .coachAnchor(tab == .custom ? CoachStop.customTab : CoachStop.tabItem(tab.rawValue))
        .modifier(TabBarWords(icon: icon, name: tab.title, value: count > 0 ? "\(count) new" : "",
                              identifier: "tab-\(tab.title)", selected: selected))
        .accessibilityHint(locked ? "Locked." : "")
        .position(x: MBTabBarMetrics.center(of: tab, width: width), y: MBTabBarMetrics.midline)
    }
}

private struct TabBarButtonFace: View {
    let tab: AppTab
    let icon: MBIcon
    let count: Int
    let width: CGFloat
    let lit: Bool
    let tint: Color

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: MBTabBarMetrics.labelGap) {
            TabBarIcon(tab: tab, icon: icon, count: count, tint: tint)
            if !type.isAccessibilitySize {
                TabBarLabel(text: tab.title, tint: tint, bold: lit)
            }
        }
        .frame(width: MBTabBarMetrics.slot(width: width), height: MBTabBarMetrics.barHeight)
        .contentShape(Rectangle())
    }
}

private struct TabBarIcon: View {
    let tab: AppTab
    let icon: MBIcon
    let count: Int
    let tint: Color

    @Environment(\.mbMotion) private var motion

    var body: some View {
        MBIconView(icon, size: MBTabBarMetrics.icon, color: tint)
            .symbolEffect(.bounce, value: motion.reduceMotion ? 0 : count)
            .symbolEffect(.bounce, value: motion.reduceMotion || tab != .custom ? 0 : MBRewardFlight.shared.storeLandings)
            .frame(width: MBTabBarMetrics.icon, height: MBTabBarMetrics.icon)
            .overlay(alignment: .topTrailing) { TabBarBadge(count: count, dot: tab == .phone) }
    }
}

private struct TabHomeButton: View {
    let width: CGFloat
    let raised: Double
    let lit: Bool
    let selected: Bool
    let home: TabHomeState
    let shades: TabShades
    let onTap: (AppTab) -> Void
    let onNextDay: () -> Void

    private var lift: CGFloat { 10 * raised }
    private var symbol: MBIcon { home.running ? .hourglass : (home.held ? .warning : .play) }
    private var count: Int { home.atHome ? 0 : home.badge }

    var body: some View {
        Button {
            if home.atHome { onNextDay() } else { onTap(.company) }
        } label: {
            TabHomeFace(width: width, raised: raised, lift: lift, lit: lit, symbol: symbol, count: count, home: home, shades: shades)
        }
        .buttonStyle(MBScalePressStyle(scale: 0.93))
        .disabled(home.atHome && (home.running || home.over))
        .opacity(home.atHome && home.over ? 0.4 : 1)
        .coachAnchor(home.atHome ? CoachStop.nextDay : CoachStop.tabItem(AppTab.company.rawValue))
        .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .global) } action: { (frame: CGRect) in
            MBOrigin.nextDay = CGRect(x: frame.midX - 30, y: frame.midY - 30, width: 60, height: 60)
        }
        .modifier(TabBarWords(icon: home.atHome ? symbol : .home, name: home.atHome ? home.title : AppTab.company.title,
                              value: home.atHome ? home.detail : (count > 0 ? "\(count) new" : ""),
                              identifier: home.atHome ? "next-day" : "tab-\(AppTab.company.title)", selected: !home.atHome && selected))
        .position(x: MBTabBarMetrics.center(of: .company, width: width), y: MBTabBarMetrics.midline - lift)
    }
}

private struct TabHomeFace: View {
    let width: CGFloat
    let raised: Double
    let lift: CGFloat
    let lit: Bool
    let symbol: MBIcon
    let count: Int
    let home: TabHomeState
    let shades: TabShades

    @Environment(\.dynamicTypeSize) private var type

    private var tint: Color { lit ? shades.accentInk.color : shades.ink.color }

    var body: some View {
        let large: Bool = type.isAccessibilitySize
        let resting: CGFloat = large ? 0 : -7
        ZStack {
            TabHomeDisc(raised: raised, symbol: symbol, count: count, running: home.running, dial: home.dial, tint: tint, shades: shades)
                .offset(y: resting * (1 - raised) - lift)
            if !large {
                TabBarLabel(text: AppTab.company.title, tint: tint, bold: lit)
                    .opacity(min(max(1 - raised * 2, 0), 1))
                    .offset(y: MBTabBarMetrics.labelDrop + lift)
                    .accessibilityHidden(raised > 0.25)
                TabBarLabel(text: home.short, tint: shades.ink.color, bold: true)
                    .opacity(min(max(raised * 3 - 2, 0), 1))
                    .offset(y: 19 + lift)
                    .accessibilityHidden(raised < 0.75)
            }
        }
        .frame(width: max(MBTabBarMetrics.slot(width: width), 64), height: 72)
        .contentShape(Rectangle())
    }
}

private struct TabHomeDisc: View {
    let raised: Double
    let symbol: MBIcon
    let count: Int
    let running: Bool
    let dial: Double
    let tint: Color
    let shades: TabShades

    @Environment(\.mbMotion) private var motion

    var body: some View {
        ZStack {
            if running {
                MBOrbSpinner(colour: shades.accentInk.color).opacity(raised)
            }
            MBOrb(raised: raised, icon: symbol, homeInk: tint, ink: shades.accentInk.color)
                .symbolEffect(.bounce, value: motion.reduceMotion ? 0 : count)
                .overlay(alignment: .topTrailing) { TabBarBadge(count: count, dot: false) }
            MBOrbDial(value: dial, colour: shades.accent.color)
                .opacity(min(max(raised * 2 - 1, 0), 1))
        }
    }
}

private struct TabBarWords: ViewModifier {
    let icon: MBIcon
    let name: String
    let value: String
    let identifier: String
    let selected: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityShowsLargeContentViewer {
                MBIconView(icon, size: 22, color: MB.ink)
                Text(name)
            }
            .accessibilityLabel(name)
            .accessibilityValue(value)
            .accessibilityIdentifier(identifier)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct TabBarLabel: View {
    let text: String
    let tint: Color
    let bold: Bool

    var body: some View {
        Text(text)
            .mbText(.barLabel, color: tint)
            .fontWeight(bold ? .bold : nil)
            .lineLimit(1)
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

private struct TabBarBadge: View {
    let count: Int
    let dot: Bool

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if count > 0 {
            if dot || type.isAccessibilitySize {
                Circle().fill(MB.badge).frame(width: 10, height: 10).offset(x: 5, y: -4)
            } else {
                MBBadge(count: count).fixedSize().offset(x: 14, y: -11)
            }
        }
    }
}
