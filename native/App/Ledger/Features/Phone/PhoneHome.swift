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
        let badges: [PhoneApp: Int] = store.phoneBadges(live: tabActive)
        let states: [PhoneApp: GateVisibility] = Dictionary(uniqueKeysWithValues: PhoneApp.launcher.map { (a: PhoneApp) in (a, state(a, s)) })
        let ordered: [PhoneApp] = order.filter { (a: PhoneApp) -> Bool in states[a] != .hidden }
        let openApps: Set<PhoneApp> = Set(ordered.filter { (a: PhoneApp) -> Bool in states[a] == .open })
        return ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let s {
                    Text(s.dayTitle + " \u{00B7} " + s.dayLine)
                        .mbText(.screenTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, MB.Space.xs)
                        .accessibilityLabel(s.daySpoken)
                        .accessibilityAddTraits(.isHeader)
                    PhoneWidgetRows(s: s, open: openApp)
                }
                icons(ordered, states: states, badges: badges, progress: s?.progress ?? [:])
                    .coachAnchor(.phoneHome)
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.m)
            .padding(.bottom, MB.Space.l)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .mbClearsTabBar { MBGround().environment(\.mbPlaceGround, .picture(.file("ground.home"))) }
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

    private func icons(_ ordered: [PhoneApp], states: [PhoneApp: GateVisibility], badges: [PhoneApp: Int], progress: [PhoneApp: Double]) -> some View {
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top),
                                        count: type.isAccessibilitySize ? 1 : PhoneHomeFit.columns)
        return LazyVGrid(columns: columns, spacing: MB.Space.page) {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { (i: Int, app: PhoneApp) in
                cell(app, state: states[app] ?? .open, badge: badges[app] ?? 0, progress: progress[app], ordered: ordered)
                    .modifier(PhoneEntrance(index: i, active: entering))
            }
        }
    }

    private func cell(_ app: PhoneApp, state: GateVisibility, badge: Int, progress: Double?, ordered: [PhoneApp]) -> some View {
        let reason: String? = state.lockText
        return Button {
            if let reason {
                shake[app, default: 0] += 1
                MBHaptics.play(.refuse)
                store.tellLocked(app, reason: reason)
            } else {
                openApp(app)
            }
        } label: {
            PhoneIconLabel(app: app, badge: badge, locked: reason != nil, rim: rim.contains(app),
                           unlocking: unlocking.contains(app), reduceMotion: reduceMotion)
                .mbShake(shake[app] ?? 0)
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .coachAnchor(.phoneApp(app.title))
        .accessibilityIdentifier("phone-app-\(app.title)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.title)
        .accessibilityValue(reason.map { (r: String) -> String in "Locked. " + r } ?? (badge > 0 ? "\(badge) new" : ""))
        .accessibilityHint(reason == nil ? "" : (progress.map { (p: Double) -> String in "\(Figures.percent(p, decimals: 0)) of the way" } ?? ""))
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
    static let columns = 4
    static let icon: CGFloat = 58
}

private struct PhoneEntrance: ViewModifier {
    let index: Int
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active { content.mbStagger(index) } else { content }
    }
}

private struct PhoneIconLabel: View {
    let app: PhoneApp
    let badge: Int
    let locked: Bool
    let rim: Bool
    let unlocking: Bool
    let reduceMotion: Bool
    @Environment(\.dynamicTypeSize) private var type
    @State private var grey: Double = 1
    @State private var sheen: CGFloat = -0.4
    @State private var sheenOn = false

    var body: some View {
        if type.isAccessibilitySize {
            HStack(spacing: MB.Space.m) {
                icon
                title
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        } else {
            VStack(spacing: MB.Space.xs) {
                icon
                title
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
    }

    private var title: some View {
        Text(app.title).mbText(.caption, color: locked ? MB.inkSoft : MB.ink)
    }

    private var icon: some View {
        let size: CGFloat = PhoneHomeFit.icon
        let shape = RoundedRectangle(cornerRadius: MBAppIcon.corner(size), style: .continuous)
        return ZStack {
            MBAppIcon(app: app, size: size, locked: locked)
            if unlocking {
                MBAppIcon(app: app, size: size, locked: true)
                    .opacity(grey)
                    .allowsHitTesting(false)
                if sheenOn && !reduceMotion {
                    LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: size * 0.42, height: size)
                        .rotationEffect(.degrees(15))
                        .offset(x: size * sheen)
                        .blendMode(.plusLighter)
                        .frame(width: size, height: size)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
            if rim && !locked {
                shape.strokeBorder(app.mbAccent.color, lineWidth: MB.Stroke.rim)
                    .frame(width: size, height: size)
                    .mbGlow(app.mbAccent.color.opacity(0.4), radius: MB.Space.m)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if badge > 0 && !locked {
                MBBadge(count: badge).mbCornerPin(MBAppIcon.corner(size) * 0.3)
            }
        }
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

struct PhoneWidgetRows: View {
    let s: PhoneHomeSummary
    let open: (PhoneApp) -> Void
    @Environment(\.dynamicTypeSize) private var type

    static let sparkWidth: CGFloat = 64

    var body: some View {
        VStack(spacing: 0) {
            balance
            divider
            bill
            if let mover = s.mover {
                divider
                moverRow(mover)
            }
        }
        .frame(maxWidth: .infinity)
        .mbCard()
    }

    private var divider: some View {
        Rectangle().fill(MB.hairFaint).frame(height: MB.Stroke.hair)
    }

    private func line<Trailing: View>(_ icon: MBIcon, _ title: String, _ detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        let large: Bool = type.isAccessibilitySize
        let layout: AnyLayout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs)) : AnyLayout(HStackLayout(spacing: MB.Space.m))
        return HStack(alignment: large ? .top : .center, spacing: MB.Space.m) {
            MBIconView(icon, size: MB.Icon.s, color: MB.brass)
            layout {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.bodyStrong, color: MB.ink).lineLimit(large ? nil : 1)
                    if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(large ? nil : 1) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing().fixedSize(horizontal: !large, vertical: true)
            }
        }
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
    }

    private var balance: some View {
        let tone: MBSparkline.Tone = (s.balanceSpark.last ?? 0) >= (s.balanceSpark.first ?? 0) ? .gain : .loss
        let spoken: String = MBMoneyFormat.parts(s.balance, currency: s.currency, signed: false, short: false).spoken
        return Button { open(.bank) } label: {
            line(.bank, "Bank balance", "") {
                HStack(spacing: MB.Space.s) {
                    if !type.isAccessibilitySize {
                        MBSparkline(points: s.balanceSpark, tone: tone)
                            .frame(width: Self.sparkWidth)
                            .accessibilityHidden(true)
                    }
                    MBRollingFigure(value: s.balance, currency: s.currency, role: .rowFigure, kind: .amount)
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
                line(.calendar, bill.title, "Next bill, " + bill.whenText) {
                    HStack(spacing: MB.Space.s) {
                        if bill.isDue { MBStatusPill(text: "Due", state: .tight) }
                        MBMoney(amount: bill.amount, currency: s.currency, role: .rowFigure, kind: .cost)
                    }
                }
            } else {
                line(.check, "No bills due", "") { EmptyView() }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("phone-widget-bill")
    }

    private func moverRow(_ mover: PhoneMoverLine) -> some View {
        Button { open(.market) } label: {
            line(.chartUp, mover.title, "Market mover, " + mover.detail) {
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
