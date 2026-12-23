import Countries
import SwiftUI
import GameCore
import Simulation
import Businesses

struct PhoneHome: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbTabActive) private var tabActive
    @State private var order: [PhoneApp] = PhoneLayout.saved()
    @State private var entering: Bool = !PhoneHomeEntrance.played
    @State private var unlocking: Set<PhoneApp> = []
    @State private var rim: Set<PhoneApp> = PhoneLayout.rimApps()
    @State private var shake: [PhoneApp: Int] = [:]
    @State private var welcomed: Bool = false

    var body: some View {
        NavigationStack(path: Binding(get: { store.phonePath }, set: { store.setPhonePath($0) })) {
            home
                .companyRouteDestinations()
        }
        .environment(\.mbPlaceGround, store.phonePath.placeGround)
        .mbPhoneStyle(store.phonePath.look)
    }

    private func state(_ app: PhoneApp, _ s: PhoneHomeSummary?) -> GateVisibility {
        s?.gates[app] ?? .open
    }

    private func sweep(_ open: Set<PhoneApp>) {
        guard !open.isEmpty else { return }
        guard let seen = PhoneLayout.seenOpen() else {
            PhoneLayout.markSeenOpen(open)
            return
        }
        let fresh: Set<PhoneApp> = open.subtracting(seen)
        guard !fresh.isEmpty else { return }
        unlocking.formUnion(fresh)
        rim.formUnion(fresh)
        PhoneLayout.markSeenOpen(seen.union(fresh))
        PhoneLayout.markRim(rim)
    }

    private var home: some View {
        _ = store.adminShown
        let s: PhoneHomeSummary? = store.summary("phone.home", live: tabActive, PhoneHomeSummary.make)
        let badges: [PhoneApp: Int] = store.phoneBadges
        let states: [PhoneApp: GateVisibility] = Dictionary(uniqueKeysWithValues: PhoneApp.launcher.map { (a: PhoneApp) in (a, state(a, s)) })
        let ordered: [PhoneApp] = order.filter { (a: PhoneApp) -> Bool in states[a] != .hidden }
        let openApps: Set<PhoneApp> = Set(ordered.filter { (a: PhoneApp) -> Bool in states[a] == .open })
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.l, alignment: .top),
                                        count: type.isAccessibilitySize ? 1 : PhoneHomeFit.columns)
        return ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("Phone")
                    .mbText(.pageTitle)
                    .padding(.horizontal, MB.Space.xs)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: MB.Space.l) {
                    ForEach(Array(ordered.enumerated()), id: \.element.id) { (i: Int, app: PhoneApp) in
                        cell(app, state: states[app] ?? .open, badge: badges[app] ?? 0, s: s, ordered: ordered)
                            .modifier(PhoneEntrance(index: i, active: entering))
                    }
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.stageSide)
            .padding(.bottom, MB.Space.l)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .mbClearsTabBar()
        .background(MBGround().environment(\.mbPlaceGround, .picture(.file("ground.home"))))
        .mbPhoneStyle(.phoneHome)
        .id(store.rootToken(.phone))
        .onAppear { if tabActive { arrive(openApps) } }
        .onChange(of: tabActive) { _, now in if now && !welcomed && store.phonePath.isEmpty { arrive(openApps) } }
        .onChange(of: openApps) { _, now in if tabActive { sweep(now) } }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("phone-home")
        .mbTabLive()
    }

    private func arrive(_ open: Set<PhoneApp>) {
        welcomed = true
        store.endVisits()
        sweep(open)
        PhoneHomeEntrance.played = true
    }

    private func openApp(_ app: PhoneApp) {
        store.openApp(app)
    }

    private func figure(_ app: PhoneApp, state: GateVisibility, badge: Int, s: PhoneHomeSummary?) -> String {
        if state.lockText != nil { return "Locked" }
        if app == .inbox && badge > 0 { return "\(badge) to read" }
        return s?.figures[app] ?? ""
    }

    private func cell(_ app: PhoneApp, state: GateVisibility, badge: Int, s: PhoneHomeSummary?, ordered: [PhoneApp]) -> some View {
        let reason: String? = state.lockText
        let line: String = figure(app, state: state, badge: badge, s: s)
        return Button {
            if let reason {
                shake[app, default: 0] += 1
                MBHaptics.play(.refuse)
                store.tellLocked(app, reason: reason)
            } else {
                openApp(app)
            }
        } label: {
            PhoneTile(app: app, line: line, badge: badge, locked: reason != nil, rim: rim.contains(app),
                      unlocking: unlocking.contains(app), reduceMotion: reduceMotion)
                .mbShake(shake[app] ?? 0)
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityIdentifier("phone-app-\(app.title)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.title)
        .accessibilityValue(reason.map { (r: String) -> String in "Locked. " + r }
                            ?? (badge > 0 ? "\(badge) new, " + line : line))
        .accessibilityHint(reason == nil ? "" : (s?.progress[app].map { (p: Double) -> String in "\(Figures.percent(p, decimals: 0)) of the way" } ?? ""))
        .accessibilityAddTraits(.isButton)
        .draggable(app.rawValue)
        .dropDestination(for: String.self) { (items: [String], _: CGPoint) -> Bool in
            guard let raw = items.first, let moved = PhoneApp(rawValue: raw), moved != app else { return false }
            withAnimation(MBMotion.enter) { order = PhoneLayout.move(moved, before: app, in: ordered) }
            MBHaptics.play(.tick)
            return true
        }
    }
}

enum PhoneHomeEntrance {
    static var played = false
}

enum PhoneHomeFit {
    static let columns = 2
}

private struct PhoneEntrance: ViewModifier {
    let index: Int
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active { content.mbStagger(index) } else { content }
    }
}

private struct PhoneTile: View {
    let app: PhoneApp
    let line: String
    let badge: Int
    let locked: Bool
    let rim: Bool
    let unlocking: Bool
    let reduceMotion: Bool
    @State private var grey: Double = 1
    @State private var sheen: CGFloat = -0.4
    @State private var sheenOn = false

    private var colour: Double {
        if locked { return 0 }
        return unlocking ? 1 - grey : 1
    }

    var body: some View {
        let accent: MBAccent = app.mbAccent
        let shape = RoundedRectangle(cornerRadius: MBAppLook.phoneHome.radii.card, style: .continuous)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top) {
                MBIconView(app.mbIcon, size: MB.Icon.l + MB.Space.snug, color: accent.color)
                Spacer(minLength: MB.Space.s)
                if locked {
                    MBIconView(.lock, size: MB.Icon.m, color: MBAppLook.phoneHome.inkSoft)
                } else if badge > 0 {
                    MBBadge(count: badge)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(app.title)
                    .mbText(.cardTitle, color: locked ? MB.inkSoft : MB.ink)
                    .mbOneLine()
                Text(line)
                    .mbText(.caption, color: MB.inkSoft)
                    .mbOneLine()
            }
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity, minHeight: MBPhoneGlass.tileHeight, alignment: .leading)
        .background {
            ZStack(alignment: .topLeading) {
                shape.fill(MBAppLook.phoneHome.surface)
                Circle()
                    .fill(RadialGradient(colors: [accent.color.opacity(MBPhoneGlass.tileGlow), accent.color.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: MBPhoneGlass.tileHeight / 2))
                    .frame(width: MBPhoneGlass.tileHeight, height: MBPhoneGlass.tileHeight)
                    .offset(x: -MBPhoneGlass.tileHeight / 4, y: -MBPhoneGlass.tileHeight / 3)
            }
            .clipShape(shape)
            .mbDrop(MBAppLook.phoneHome.shadow, radius: MBPhoneGlass.shadowRadius, y: MBPhoneGlass.shadowDrop)
        }
        .overlay { shape.strokeBorder(MBAppLook.phoneHome.edge, lineWidth: MB.Stroke.hair) }
        .overlay {
            if rim && !locked {
                shape.strokeBorder(accent.color, lineWidth: MB.Stroke.rim)
                    .mbGlow(accent.color.opacity(MBPhoneGlass.tileGlow), radius: MB.Space.m)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if sheenOn && !reduceMotion {
                GeometryReader { geo in
                    LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 0.42)
                        .rotationEffect(.degrees(15))
                        .offset(x: geo.size.width * sheen)
                        .blendMode(.plusLighter)
                }
                .clipShape(shape)
                .allowsHitTesting(false)
            }
        }
        .saturation(colour)
        .contentShape(shape)
        .task(id: unlocking) {
            guard unlocking else { return }
            grey = 1
            if reduceMotion {
                withAnimation(MBMotion.timed(.easeOut, MBMotion.quick)) { grey = 0 }
                return
            }
            withAnimation(MBMotion.timed(.easeInOut, MBMotion.long)) { grey = 0 }
            try? await Task.sleep(for: .seconds(0.15))
            sheen = -0.4
            sheenOn = true
            withAnimation(MBMotion.timed(.easeOut, MBMotion.long)) { sheen = 1.4 }
        }
    }
}

enum PhoneLayout {
    static let key = "phoneAppOrder"
    static let seenOpenKey = "phone.seenOpenApps"
    static let rimKey = "phone.rimApps"

    private static func read(_ key: String) -> Set<PhoneApp>? {
        guard let raw = UserDefaults.standard.string(forKey: key) else { return nil }
        return Set(raw.split(separator: ",").compactMap { (p: Substring) -> PhoneApp? in PhoneApp(rawValue: String(p)) })
    }

    private static func write(_ apps: Set<PhoneApp>, _ key: String) {
        UserDefaults.standard.set(apps.map { (a: PhoneApp) -> String in a.rawValue }.sorted().joined(separator: ","), forKey: key)
    }

    static func seenOpen() -> Set<PhoneApp>? { read(seenOpenKey) }
    static func markSeenOpen(_ apps: Set<PhoneApp>) { write(apps, seenOpenKey) }
    static func rimApps() -> Set<PhoneApp> { read(rimKey) ?? [] }
    static func markRim(_ apps: Set<PhoneApp>) { write(apps, rimKey) }
    static func clearRim(_ app: PhoneApp) {
        var apps: Set<PhoneApp> = rimApps()
        guard apps.remove(app) != nil else { return }
        markRim(apps)
    }

    static func saved() -> [PhoneApp] {
        let raw: [String] = UserDefaults.standard.stringArray(forKey: key) ?? []
        let known: [PhoneApp] = raw.compactMap { (r: String) -> PhoneApp? in PhoneApp(rawValue: r) }
        let rest: [PhoneApp] = PhoneApp.launcher.filter { (a: PhoneApp) -> Bool in !known.contains(a) }
        var all: [PhoneApp] = known.filter { (a: PhoneApp) -> Bool in PhoneApp.launcher.contains(a) } + rest
        var seen: Set<PhoneApp> = []
        all = all.filter { (a: PhoneApp) -> Bool in seen.insert(a).inserted }
        return all
    }

    static func move(_ app: PhoneApp, before target: PhoneApp, in shown: [PhoneApp]) -> [PhoneApp] {
        var full: [PhoneApp] = saved()
        full.removeAll { (a: PhoneApp) -> Bool in a == app }
        let at: Int = full.firstIndex(of: target) ?? full.count
        full.insert(app, at: at)
        UserDefaults.standard.set(full.map { (a: PhoneApp) -> String in a.rawValue }, forKey: key)
        return full
    }
}
