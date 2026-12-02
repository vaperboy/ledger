import SwiftUI
import GameCore
import Simulation
import Businesses

struct PhoneHome: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    private var path: PhonePath { PhonePath(store: store) }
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
    }

    private func state(_ app: PhoneApp, _ s: PhoneHomeSummary?, _ badges: [PhoneApp: Int]) -> GateVisibility {
        guard let s else { return .open }
        let waiting: Bool = (badges[app] ?? 0) > 0 || (app == .desk && s.deskWaiting)
        return (waiting && app != .admin) ? .open : (s.gates[app] ?? .open)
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
        let s: PhoneHomeSummary? = store.summary("phone.home", PhoneHomeSummary.make)
        let badges: [PhoneApp: Int] = store.phoneBadges
        let states: [PhoneApp: GateVisibility] = Dictionary(uniqueKeysWithValues: PhoneApp.launcher.map { (a: PhoneApp) in (a, state(a, s, badges)) })
        let ordered: [PhoneApp] = order.filter { (a: PhoneApp) -> Bool in states[a] != .hidden }
        let openApps: Set<PhoneApp> = Set(ordered.filter { (a: PhoneApp) -> Bool in states[a] == .open })
        let rows: [[PhoneApp]] = stride(from: 0, to: ordered.count, by: 4).map { (i: Int) -> [PhoneApp] in Array(ordered[i ..< min(i + 4, ordered.count)]) }
        return MBScroll {
            VStack(alignment: .leading, spacing: 0) {
                if let s {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(s.dayTitle).mbText(.heroFigure)
                        Text(s.dayLine).mbText(.caption)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(s.daySpoken)
                    .padding(.top, MB.Space.xl)
                    .modifier(PhoneEntrance(index: 0, active: entering))

                    MBCardGrid(items: widgetItems(s)) { (item: MBGridItem) in
                        widget(item.id, s)
                    }
                    .padding(.top, MB.Space.l)
                    .modifier(PhoneEntrance(index: 1, active: entering))
                }
                VStack(spacing: MB.Space.l) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { (r: Int, row: [PhoneApp]) in
                        HStack(alignment: .top, spacing: MB.Space.gutter) {
                            ForEach(row) { (app: PhoneApp) in
                                cell(app, state: states[app] ?? .open, badge: badges[app] ?? 0, s: s, ordered: ordered)
                            }
                            ForEach(0 ..< (4 - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                        }
                        .modifier(PhoneEntrance(index: r + 2, active: entering))
                    }
                }
                .padding(.top, MB.Space.xl)
                .coachAnchor(.phoneGrid)
            }
        }
        .background(MBGround())
        .id(store.rootToken(.phone))
        .onAppear {
            store.endVisits()
            sweep(openApps)
            PhoneHomeEntrance.played = true
        }
        .onChange(of: openApps) { _, now in sweep(now) }
        .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: MB.Space.tabBarClearance) }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("phone-home")
        .mbPageUnder(.phone)
    }

    private func widgetItems(_ s: PhoneHomeSummary) -> [MBGridItem] {
        var items: [MBGridItem] = [
            MBGridItem(id: "w.balance", span: .half, kind: .half, priority: 0),
            MBGridItem(id: "w.bill", span: .half, kind: .half, priority: 1)
        ]
        if s.mover != nil { items.append(MBGridItem(id: "w.mover", span: .full, kind: .strip, priority: 2)) }
        return items
    }

    @ViewBuilder
    private func widget(_ id: String, _ s: PhoneHomeSummary) -> some View {
        switch id {
        case "w.balance":
            Button { openApp(.bank) } label: { PhoneBalanceWidget(s: s) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("phone-widget-bank")
        case "w.bill":
            Button { openApp(.bank) } label: { PhoneBillWidget(s: s) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("phone-widget-bill")
        default:
            if let mover = s.mover {
                Button { openApp(.market) } label: { PhoneMoverWidget(mover: mover) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("phone-widget-market")
            }
        }
    }

    private func openApp(_ app: PhoneApp) {
        store.zoomSlots[NavRoute.app(app).key] = ""
        path.append(.app(app))
    }

    private func cell(_ app: PhoneApp, state: GateVisibility, badge: Int, s: PhoneHomeSummary?, ordered: [PhoneApp]) -> some View {
        let reason: String? = state.lockText
        let dot: Bool = app == .desk && (s?.deskWaiting ?? false) && badge == 0
        return Button {
            if let reason {
                shake[app, default: 0] += 1
                MBHaptics.play(.refuse)
                store.tellLocked(app, reason: reason)
            } else {
                openApp(app)
            }
        } label: {
            VStack(spacing: MB.Space.xs) {
                PhoneIconTile(app: app, badge: badge, dot: dot, locked: reason != nil, rim: rim.contains(app), unlocking: unlocking.contains(app), reduceMotion: reduceMotion)
                    .mbShake(shake[app] ?? 0)
                Text(app.title)
                    .mbText(.micro, color: reason != nil ? MB.inkFaint : MB.inkSoft)
                    .lineLimit(1)
                    .mbTravelSource(id: "name-app.\(app.rawValue)", text: app.title)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MBAppIconButtonStyle())
        .accessibilityIdentifier("phone-app-\(app.title)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.title)
        .accessibilityValue(badge > 0 ? "\(badge) new" : (dot ? "Today's question is waiting" : ""))
        .accessibilityHint(reason.map { "Locked. " + $0 } ?? "")
        .accessibilityAddTraits(.isButton)
        .coachAnchor(.phoneBank, enabled: app == .bank)
        .coachAnchor(.phoneInbox, enabled: app == .inbox)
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
        let shape = RoundedRectangle(cornerRadius: MBAppIcon.corner(60), style: .continuous)
        ZStack {
            MBAppIcon(app: app, size: 60, locked: locked)
            if unlocking {
                MBAppIcon(app: app, size: 60, locked: true)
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
                    .frame(width: 60, height: 60)
                    .clipShape(shape)
                    .allowsHitTesting(false)
                }
            }
            if rim && !locked {
                shape.strokeBorder(MB.brassHi, lineWidth: 1.5)
                    .frame(width: 60, height: 60)
                    .mbGlow(MB.glowHot, radius: 10)
                    .allowsHitTesting(false)
            }
        }
        .mbGrowSource(.app(app))
        .overlay(alignment: .topTrailing) {
            if badge > 0, !locked {
                MBBadge(count: badge).offset(x: 6, y: -6)
            } else if dot, !locked {
                MBNewDot().offset(x: 3, y: -3)
            }
        }
        .task(id: unlocking) {
            guard unlocking else { return }
            grey = 1
            if reduceMotion {
                withAnimation(MBMotion.timed(.easeOut, 0.15)) { grey = 0 }
                return
            }
            withAnimation(MBMotion.timed(.easeInOut, 0.6)) { grey = 0 }
            try? await Task.sleep(for: .seconds(0.15))
            sheen = -0.4
            sheenOn = true
            withAnimation(MBMotion.timed(.easeOut, 0.6)) { sheen = 1.4 }
        }
    }
}

private struct PhoneWidgetHeader<Trailing: View>: View {
    let icon: MBIcon
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBIconTile(icon: icon, accent: PhoneApp.bank.mbAccent, size: 28)
            Text(title).mbText(.caption)
            Spacer(minLength: 0)
            trailing()
        }
        .frame(minHeight: 28)
    }
}

private struct PhoneBalanceWidget: View {
    let s: PhoneHomeSummary

    var body: some View {
        let tone: MBSparkline.Tone = (s.balanceSpark.last ?? 0) >= (s.balanceSpark.first ?? 0) ? .gain : .loss
        let spoken: String = MBMoneyFormat.parts(s.balance, currency: s.currency, signed: false, short: false).spoken
        VStack(alignment: .leading, spacing: MB.Space.s) {
            PhoneWidgetHeader(icon: PhoneApp.bank.mbIcon, title: "Bank") { EmptyView() }
            MBRollingFigure(value: s.balance, currency: s.currency, role: .cardFigure, kind: .amount)
            Spacer(minLength: 0)
            HStack {
                Spacer(minLength: 0)
                MBSparkline(points: s.balanceSpark, tone: tone)
                    .frame(width: 64, height: 30)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mbCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bank balance, \(spoken)")
    }
}

private struct PhoneBillWidget: View {
    let s: PhoneHomeSummary

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            PhoneWidgetHeader(icon: .calendar, title: "Next bill") {
                if let bill = s.bill, bill.isDue { MBStatusPill(text: "Due", state: .tight) }
            }
            if let bill = s.bill {
                Text(bill.title).mbText(.name).lineLimit(1)
                MBMoney(amount: bill.amount, currency: s.currency, role: .rowFigure, kind: .cost)
                Spacer(minLength: 0)
                Text(bill.whenText).mbText(.caption)
            } else {
                MBIconView(.check, size: MB.Icon.s, color: MB.gain)
                Spacer(minLength: 0)
                Text("No bills due").mbText(.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mbCard()
    }
}

private struct PhoneMoverWidget: View {
    let mover: PhoneMoverLine

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBAppIcon(app: .market, size: 28, badge: nil)
            VStack(alignment: .leading, spacing: 0) {
                Text(mover.title).mbText(.name).lineLimit(1)
                Text(mover.detail).mbText(.caption).lineLimit(1)
            }
            Spacer(minLength: 0)
            MBPill(text: mover.text, direction: mover.isGain ? .up : .down)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

@MainActor struct PhonePath {
    var store: GameStore
    func append(_ page: NavRoute) { store.setPhonePath(store.phonePath + [page]) }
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
