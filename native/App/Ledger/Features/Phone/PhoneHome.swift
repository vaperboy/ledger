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
    @ObservedObject private var season = SeasonModel.shared
    @State private var order: [PhoneApp] = PhoneLayout.saved()
    @State private var entering: Bool = !PhoneHomeEntrance.played
    @State private var unlocking: Set<PhoneApp> = []
    @State private var rim: Set<PhoneApp> = PhoneLayout.rimApps()
    @State private var shake: [PhoneApp: Int] = [:]

    var body: some View {
        NavigationStack(path: Binding(get: { store.phonePath }, set: { store.setPhonePath($0) })) {
            home
                .companyRouteDestinations()
        }
        .environment(\.mbPlaceGround, store.phonePath.placeGround)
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
        let rows: [[PhoneApp]] = stride(from: 0, to: ordered.count, by: PhoneHomeFit.columns).map { (i: Int) -> [PhoneApp] in
            Array(ordered[i ..< min(i + PhoneHomeFit.columns, ordered.count)])
        }
        func screen(_ fit: PhoneHomeFit, list: Bool = false) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                if let s {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(s.dayTitle).mbText(.heroFigure)
                        Text(s.dayLine).mbText(.caption)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(s.daySpoken)
                    .padding(.top, fit.top)
                    .modifier(PhoneEntrance(index: 0, active: entering))

                    PhoneWidgetRows(s: s, showsMover: fit.showsMover, open: openApp)
                        .padding(.top, fit.top / 2)
                        .modifier(PhoneEntrance(index: 1, active: entering))
                }
                if list {
                    VStack(spacing: MB.Space.s) {
                        ForEach(Array(ordered.enumerated()), id: \.element.id) { (r: Int, app: PhoneApp) in
                            cell(app, fit: fit, state: states[app] ?? .open, badge: badges[app] ?? 0, s: s, ordered: ordered, list: true)
                                .modifier(PhoneEntrance(index: r + 2, active: entering))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, fit.top)
                } else {
                    VStack(spacing: fit.rowGap) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { (r: Int, row: [PhoneApp]) in
                            HStack(alignment: .top, spacing: PhoneHomeFit.columnGap) {
                                ForEach(row) { (app: PhoneApp) in
                                    cell(app, fit: fit, state: states[app] ?? .open, badge: badges[app] ?? 0, s: s, ordered: ordered, list: false)
                                }
                                ForEach(0 ..< (PhoneHomeFit.columns - row.count), id: \.self) { _ in Color.clear.frame(width: fit.cell) }
                            }
                            .modifier(PhoneEntrance(index: r + 2, active: entering))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, fit.top)
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.l)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        return Group {
            if type.isAccessibilitySize {
                ScrollView { screen(.snug, list: true) }.scrollIndicators(.hidden)
            } else {
                ViewThatFits(in: .vertical) {
                    screen(.roomy)
                    screen(.snug)
                    screen(.tight)
                    ScrollView { screen(.packed) }.scrollIndicators(.hidden)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .mbClearsTabBar()
        .background(MBGround().environment(\.mbPlaceGround, .picture(.file("ground.home"))))
        .id(store.rootToken(.phone))
        .onAppear {
            store.endVisits()
            sweep(openApps)
            PhoneHomeEntrance.played = true
        }
        .onChange(of: openApps) { _, now in sweep(now) }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("phone-home")
        .mbTabLive()
    }

    private func openApp(_ app: PhoneApp) {
        store.openApp(app)
    }

    private func cell(_ app: PhoneApp, fit: PhoneHomeFit, state: GateVisibility, badge: Int, s: PhoneHomeSummary?, ordered: [PhoneApp], list: Bool) -> some View {
        let size: CGFloat = fit.icon
        let reason: String? = state.lockText
        let dot: Bool = app == .desk && reason == nil && (s?.deskWaiting ?? false) && badge == 0
        let tile = PhoneIconTile(app: app, size: size, badge: badge, dot: dot, locked: reason != nil, rim: rim.contains(app), unlocking: unlocking.contains(app), reduceMotion: reduceMotion)
            .mbShake(shake[app] ?? 0)
        return Button {
            if let reason {
                shake[app, default: 0] += 1
                MBHaptics.play(.refuse)
                store.tellLocked(app, reason: reason)
            } else {
                openApp(app)
            }
        } label: {
            if list {
                HStack(spacing: MB.Space.m) {
                    tile
                    Text(app.title)
                        .mbText(.caption, color: reason != nil ? MB.inkFaint : MB.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            } else {
                VStack(spacing: MB.Space.xs) {
                    tile
                    Text(app.title)
                        .mbText(.micro, color: reason != nil ? MB.inkFaint : MB.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: fit.cell)
                }
                .frame(width: fit.cell)
            }
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityIdentifier("phone-app-\(app.title)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.title)
        .accessibilityValue(reason.map { (r: String) -> String in "Locked. " + r } ?? (badge > 0 ? "\(badge) new" : (dot ? "Today's question is waiting" : "")))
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

struct PhoneHomeFit {
    static let columns = 4
    static let columnGap: CGFloat = MB.Space.s
    static let roomy = PhoneHomeFit(icon: 60, rowGap: MB.Space.m, top: MB.Space.xl, showsMover: true)
    static let snug = PhoneHomeFit(icon: 56, rowGap: MB.Space.s, top: MB.Space.l, showsMover: true)
    static let tight = PhoneHomeFit(icon: 52, rowGap: MB.Space.s, top: MB.Space.m, showsMover: false)
    static let packed = PhoneHomeFit(icon: 44, rowGap: MB.Space.xs, top: MB.Space.s, showsMover: false)

    let icon: CGFloat
    let rowGap: CGFloat
    let top: CGFloat
    let showsMover: Bool

    var cell: CGFloat { icon + MB.Space.m }
}

private struct PhoneEntrance: ViewModifier {
    let index: Int
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active { content.mbStagger(index) } else { content }
    }
}

private struct PhoneIconTile: View {
    let app: PhoneApp
    let size: CGFloat
    let badge: Int
    let dot: Bool
    let locked: Bool
    let rim: Bool
    let unlocking: Bool
    let reduceMotion: Bool
    @State private var grey: Double = 1
    @State private var sheen: CGFloat = -0.4
    @State private var sheenOn = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBAppIcon.corner(size), style: .continuous)
        ZStack {
            MBAppIcon(app: app, size: size, locked: locked)
            if unlocking {
                MBAppIcon(app: app, size: size, locked: true)
                    .opacity(grey)
                    .allowsHitTesting(false)
                if sheenOn && !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.42)
                            .rotationEffect(.degrees(15))
                            .offset(x: geo.size.width * sheen)
                            .blendMode(.plusLighter)
                    }
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .allowsHitTesting(false)
                }
            }
            if rim && !locked {
                shape.strokeBorder(MB.brassHi, lineWidth: 1.5)
                    .frame(width: size, height: size)
                    .mbGlow(MB.glowHot, radius: 10)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if badge > 0, !locked {
                MBBadge(count: badge).mbCornerPin(MBAppIcon.corner(size) * 0.3)
            } else if dot, !locked {
                MBNewDot().offset(x: 3, y: -3)
            }
        }
        .zIndex(badge > 0 && !locked ? 1 : 0)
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

private struct PhoneWidgetRows: View {
    let s: PhoneHomeSummary
    let showsMover: Bool
    let open: (PhoneApp) -> Void

    var body: some View {
        MBRowStack {
            balance
            bill
            if showsMover, let mover = s.mover { moverRow(mover) }
        }
        .frame(maxWidth: .infinity)
        .mbCard()
    }

    private var balance: some View {
        let tone: MBSparkline.Tone = (s.balanceSpark.last ?? 0) >= (s.balanceSpark.first ?? 0) ? .gain : .loss
        let spoken: String = MBMoneyFormat.parts(s.balance, currency: s.currency, signed: false, short: false).spoken
        return Button { open(.bank) } label: {
            MBRow(title: "Bank balance", chevron: true) {
                MBAppIcon(app: .bank, size: 28, badge: nil)
            } trailing: {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.s) {
                        MBSparkline(points: s.balanceSpark, tone: tone)
                            .frame(width: 40, height: 20)
                            .accessibilityHidden(true)
                        MBRollingFigure(value: s.balance, currency: s.currency, role: .rowFigure, kind: .amount).fixedSize()
                    }
                    MBRollingFigure(value: s.balance, currency: s.currency, role: .rowFigure, kind: .amount).fixedSize()
                }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bank balance, \(spoken)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("phone-widget-bank")
    }

    private var bill: some View {
        Button { open(.bank) } label: {
            if let bill = s.bill {
                MBRow(title: "Next bill: " + bill.title, subtitle: bill.whenText, chevron: true) {
                    MBIconView(.calendar, size: MB.Icon.s, color: MB.brass)
                } trailing: {
                    HStack(spacing: MB.Space.s) {
                        if bill.isDue { MBStatusPill(text: "Due", state: .tight) }
                        MBMoney(amount: bill.amount, currency: s.currency, role: .rowFigure, kind: .cost)
                    }
                }
            } else {
                MBRow(title: "Next bill", subtitle: "No bills due", chevron: true) {
                    MBIconView(.check, size: MB.Icon.s, color: MB.gain)
                }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("phone-widget-bill")
    }

    private func moverRow(_ mover: PhoneMoverLine) -> some View {
        Button { open(.market) } label: {
            MBRow(title: "Market mover: " + mover.title, subtitle: mover.detail, chevron: true) {
                MBAppIcon(app: .market, size: 28, badge: nil)
            } trailing: {
                MBPill(text: mover.text, direction: mover.isGain ? .up : .down)
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("phone-widget-market")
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
