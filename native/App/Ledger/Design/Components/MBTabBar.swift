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
    var seat: AppTab? = nil

    @GestureState private var touching = false
    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            content(width: proxy.size.width)
        }
        .frame(height: MBTabBarMetrics.height)
        .coachAnchor(.tabBar)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func content(width: CGFloat) -> some View {
        let shades: TabShades = travel.blendedShades
        let homeIndex: Int = tabs.firstIndex(of: .company) ?? 0
        let position: Double = MBTabBar.shown(travel.position, seat: travel.dragging ? nil : seat, home: homeIndex, tabs: tabs)
        let centers: [Double] = tabs.map { (t: AppTab) -> Double in Double(MBTabBarMetrics.center(of: t, width: width)) }
        let homeAt: Int = tabs.firstIndex(of: .company) ?? 0
        let near: Double = min(max(1 - abs(position - Double(homeAt)), 0), 1)
        let raised: Double = home.rootHome ? near * near * (3 - 2 * near) : 0
        let drop: TabDrop = TabDrop.make(at: TabTrack.x(position: position, centers: centers), raised: raised,
                                         velocity: travel.velocity, reduceMotion: motion.reduceMotion)
        return ZStack {
            TabBarShape(width: width, drop: drop, raised: raised, shades: shades)
            ForEach(Array(tabs.enumerated()), id: \.element) { (i: Int, tab: AppTab) in
                let lit: Bool = abs(position - Double(i)) < 0.5
                if tab == .company {
                    homeItem(width: width, raised: raised, lit: lit, shades: shades)
                } else {
                    item(tab, width: width, lit: lit, shades: shades)
                }
            }
        }
        .frame(width: width, height: MBTabBarMetrics.height)
        .background { fade(shades) }
        .coordinateSpace(.named("tabbar"))
        .highPriorityGesture(pull(centers: centers))
        .onChange(of: touching) { (_: Bool, now: Bool) in
            if !now && travel.dragging { onRelease() }
        }
        .animation(MBMotion.pill, value: home.rootHome)
        .animation(MBMotion.pill, value: seat)
    }

    static func shown(_ position: Double, seat: AppTab?, home: Int, tabs: [AppTab]) -> Double {
        guard let seat, let at = tabs.firstIndex(of: seat), abs(position - Double(home)) < 0.01 else { return position }
        return Double(at)
    }

    private func fade(_ shades: TabShades) -> some View {
        let ground: Color = shades.floor.color
        return LinearGradient(stops: [.init(color: ground.opacity(0), location: 0), .init(color: ground.opacity(0.85), location: 0.62), .init(color: ground, location: 1)],
                              startPoint: .top, endPoint: .bottom)
            .opacity(1 - shades.open)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
    }

    private func pull(centers: [Double]) -> some Gesture {
        DragGesture(minimumDistance: 7, coordinateSpace: .named("tabbar"))
            .updating($touching) { (_: DragGesture.Value, state: inout Bool, _: inout Transaction) in state = true }
            .onChanged { (value: DragGesture.Value) in
                let finger: Double = TabTrack.position(x: Double(value.location.x), centers: centers)
                if !travel.dragging { travel.beginDrag(finger: finger) }
                travel.drag(finger: finger, time: value.time.timeIntervalSinceReferenceDate)
            }
            .onEnded { (_: DragGesture.Value) in onRelease() }
    }

    private func item(_ tab: AppTab, width: CGFloat, lit: Bool, shades: TabShades) -> some View {
        let isLocked: Bool = locked.contains(tab)
        let count: Int = isLocked ? 0 : (badges[tab] ?? 0)
        let tint: Color = lit ? shades.accentInk.color : shades.ink.color
        let icon: MBIcon = isLocked ? .lock : tab.mbIcon
        return Button {
            onTap(tab)
        } label: {
            VStack(spacing: MBTabBarMetrics.labelGap) {
                MBIconView(icon, size: MBTabBarMetrics.icon, color: tint)
                    .symbolEffect(.bounce, value: motion.reduceMotion ? 0 : count)
                    .symbolEffect(.bounce, value: motion.reduceMotion || tab != .custom ? 0 : MBRewardFlight.shared.storeLandings)
                    .frame(width: MBTabBarMetrics.icon, height: MBTabBarMetrics.icon)
                    .overlay(alignment: .topTrailing) { badge(count) }
                if !type.isAccessibilitySize {
                    label(tab.title, tint: tint, bold: lit)
                }
            }
            .frame(width: MBTabBarMetrics.slot(width: width), height: MBTabBarMetrics.barHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            if tab == .custom { MBRewardFlight.shared.storeTabFrame = frame }
        }
        .coachAnchor(tab == .custom ? CoachStop.customTab : CoachStop.tabItem(tab.rawValue))
        .accessibilityShowsLargeContentViewer {
            MBIconView(icon, size: 22, color: MB.ink)
            Text(tab.title)
        }
        .accessibilityLabel(tab.title)
        .accessibilityValue(count > 0 ? "\(count) new" : "")
        .accessibilityHint(isLocked ? "Locked." : "")
        .accessibilityIdentifier("tab-\(tab.title)")
        .accessibilityAddTraits(tab == (seat ?? selection) ? [.isButton, .isSelected] : .isButton)
        .position(x: MBTabBarMetrics.center(of: tab, width: width), y: MBTabBarMetrics.midline)
    }

    private func homeItem(width: CGFloat, raised: Double, lit: Bool, shades: TabShades) -> some View {
        let tint: Color = lit ? shades.accentInk.color : shades.ink.color
        let large: Bool = type.isAccessibilitySize
        let resting: CGFloat = large ? 0 : -7
        let lift: CGFloat = 10 * raised
        let symbol: MBIcon = home.running ? .hourglass : (home.held ? .warning : .play)
        let count: Int = home.atHome ? 0 : home.badge
        let name: String = home.atHome ? home.title : AppTab.company.title
        return Button {
            if home.atHome { onNextDay() } else { onTap(.company) }
        } label: {
            ZStack {
                ZStack {
                    if home.running {
                        MBOrbSpinner(colour: shades.accentInk.color).opacity(raised)
                    }
                    MBOrb(raised: raised, icon: symbol, homeInk: tint, ink: shades.accentInk.color)
                        .symbolEffect(.bounce, value: motion.reduceMotion ? 0 : count)
                        .overlay(alignment: .topTrailing) { badge(count) }
                    MBOrbDial(value: home.dial, colour: shades.accent.color)
                        .opacity(min(max(raised * 2 - 1, 0), 1))
                }
                .offset(y: resting * (1 - raised) - lift)
                if !large {
                    label(AppTab.company.title, tint: tint, bold: lit)
                        .opacity(min(max(1 - raised * 2, 0), 1))
                        .offset(y: MBTabBarMetrics.labelDrop + lift)
                        .accessibilityHidden(raised > 0.25)
                    label(home.short, tint: shades.ink.color, bold: true)
                        .opacity(min(max(raised * 3 - 2, 0), 1))
                        .offset(y: 19 + lift)
                        .accessibilityHidden(raised < 0.75)
                }
            }
            .frame(width: max(MBTabBarMetrics.slot(width: width), 64), height: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.93))
        .disabled(home.atHome && (home.running || home.over))
        .opacity(home.atHome && home.over ? 0.4 : 1)
        .coachAnchor(home.atHome ? CoachStop.nextDay : CoachStop.tabItem(AppTab.company.rawValue))
        .accessibilityShowsLargeContentViewer {
            MBIconView(home.atHome ? symbol : .home, size: 22, color: MB.ink)
            Text(name)
        }
        .accessibilityLabel(name)
        .accessibilityValue(home.atHome ? home.detail : (count > 0 ? "\(count) new" : ""))
        .accessibilityIdentifier(home.atHome ? "next-day" : "tab-\(AppTab.company.title)")
        .accessibilityAddTraits(!home.atHome && (seat ?? selection) == .company ? [.isButton, .isSelected] : .isButton)
        .position(x: MBTabBarMetrics.center(of: .company, width: width), y: MBTabBarMetrics.midline - lift)
    }

    private func label(_ text: String, tint: Color, bold: Bool) -> some View {
        Text(text)
            .mbText(.barLabel, color: tint)
            .fontWeight(bold ? .bold : nil)
            .lineLimit(1)
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder private func badge(_ count: Int) -> some View {
        if count > 0 {
            if type.isAccessibilitySize {
                Circle().fill(MB.badge).frame(width: 10, height: 10).offset(x: 5, y: -4)
            } else {
                MBBadge(count: count).fixedSize().offset(x: 14, y: -11)
            }
        }
    }
}
