import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum WorldSection: Hashable {
    case overview, donate, election, president, record, shadow
}

enum WorldTab: String, CaseIterable, Hashable {
    case government = "Government", countries = "Countries", people = "People"
}

struct WorldApp: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbZoomNamespace) private var zoomNS
    @Environment(\.mbMotion) private var motion
    @ObservedObject private var world = ServerWorldStore.shared
    @State private var tab: WorldTab = .government
    @State private var room: WorldRoom?
    @State private var route: MarketRoute?
    @State private var forward = true

    var body: some View {
        Group {
            if let e = store.engine { shell(e) } else { Color.clear }
        }
        .mbScreen(title: "World", subtitle: subtitle, accent: MBAccent.civic)
        .animation(MBMotion.fade, value: tab)
        .navigationDestination(item: $room) { (r: WorldRoom) in roomScreen(r) }
        .navigationDestination(item: $route) { (r: MarketRoute) in MarketDestination(route: r) }
        .task(id: world.isLive(online)) {
            store.ensureWorld()
            if world.isLive(online) { await world.refresh(store: store) } else { world.reset() }
        }
        .task { if case .world(let p)? = store.appRequest { room = WorldRoom(p) } }
        .onChange(of: store.appRequest) { _, r in if case .world(let p)? = r { room = WorldRoom(p) } }
        .accessibilityIdentifier("world-app")
    }

    private var subtitle: String {
        switch tab {
        case .government: return "One president, one treasury, every country"
        case .countries: return "Every country, its cities and where to open a company"
        case .people: return "Who you know and how you are seen"
        }
    }

    private var tabBinding: Binding<WorldTab> {
        Binding<WorldTab>(
            get: { tab },
            set: { (new: WorldTab) -> Void in
                let all: [WorldTab] = WorldTab.allCases
                forward = (all.firstIndex(of: new) ?? 0) >= (all.firstIndex(of: tab) ?? 0)
                tab = new
            })
    }

    private var pageTransition: AnyTransition {
        if motion.reduceMotion { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? 12 : -12)), removal: .opacity)
    }

    private func shell(_ e: GameEngine) -> some View {
        VStack(spacing: 0) {
            MBSegmented(selection: tabBinding, items: WorldTab.allCases, title: { (t: WorldTab) -> String in t.rawValue },
                        style: .tabs, label: "World sections", identifier: { (t: WorldTab) -> String in "world-tab-\(t.rawValue)" })
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.s)
            ZStack {
                tabPage(tab, e)
                    .id(tab)
                    .transition(pageTransition)
            }
            .animation(MBMotion.enter, value: tab)
        }
    }

    @ViewBuilder private func tabPage(_ t: WorldTab, _ e: GameEngine) -> some View {
        switch t {
        case .government:
            if let r = store.cachedWorldRead {
                WorldOverview(e: e, r: r) { (w: WorldRoom) in room = w }
            } else {
                MBEmptyState(drawing: .error, title: "The state's books did not open.", actionTitle: "Try again", action: { store.ensureWorld() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .countries:
            WorldCountriesPage(open: { (r: MarketRoute) in route = r })
        case .people:
            WorldPeoplePage()
        }
    }

    @ViewBuilder private func roomScreen(_ r: WorldRoom) -> some View {
        if let ns = zoomNS, !motion.reduceMotion {
            roomBody(r).navigationTransition(.zoom(sourceID: r.zoomID, in: ns))
        } else {
            roomBody(r)
        }
    }

    @ViewBuilder private func roomBody(_ r: WorldRoom) -> some View {
        let back: () -> Void = { room = nil }
        if let e = store.engine, let w = store.cachedWorldRead {
            if r.isPolitics && !store.levelOpen(.politics) {
                MBScroll {
                    MBLockedCard(title: LevelGates.title(.politics), requirement: LevelGates.lockLine(.politics),
                                 progress: LevelGates.progress(.politics, e.state).fraction, preview: { EmptyView() })
                }
                .mbScreen(title: r.title, subtitle: "Not open yet", accent: r.accent)
            } else {
                switch r {
                case .donate: DonateScreen(e: e, r: w, back: back)
                case .election:
                    if world.isLive(online) { OnlineElectionScreen(back: back) } else { ElectionScreen(e: e, r: w, back: back) }
                case .president:
                    if world.isLive(online) { OnlinePresidentScreen(back: back) } else { PresidentScreen(e: e, r: w, back: back) }
                case .record: RecordScreen(e: e, r: w, back: back)
                case .shadow: ShadowScreen(e: e, back: back)
                }
            }
        } else {
            Color.clear
        }
    }
}

struct WorldOverviewKey: Equatable {
    var revision: Int
    var server: ServerElection?
    var country: ServerCountry?
    var live: Bool
}

struct WorldOverviewSummary: ScreenSummary {
    struct Mint: Equatable, Sendable, Identifiable {
        var id: Int
        var reason: String
        var date: String
        var amount: String
    }

    struct Flow: Equatable, Sendable, Identifiable {
        var id: Int
        var kind: String
        var amount: Double
    }

    var date: String
    var balance: Double
    var supply: Double
    var inflation: String
    var priceLevel: Double
    var donateLine: String
    var electionLine: String
    var deskLine: String
    var recordLine: String
    var transfer: Double
    var gains: Double
    var transferFraction: Double
    var gainsFraction: Double
    var transferText: String
    var gainsText: String
    var rateNote: String
    var failure: String?
    var seat: PresidentSeat?
    var mints: [Mint]
    var flows: [Flow]
    var priceSeries: [Double]
    var extra: Double
    var currency: Currency
    var saveID: String

    static func make(e: GameEngine, r: WorldRead, live: Bool, server: ServerElection?, country: ServerCountry?,
                     phase: ServerWorldStore.Phase, isMe: (String) -> Bool) -> WorldOverviewSummary {
        let supply: GovMoneySupply = r.gov.supply
        var pol: GovPolicy = r.gov.policy
        if live, let c = country { pol.transferTax = c.transferTax; pol.gainsTax = c.gainsTax }
        let tr: ClosedRange<Double> = GovPolicy.transferRange
        let gr: ClosedRange<Double> = GovPolicy.gainsRange
        let from: Int = max(1, r.week - 25)
        let series: [Double] = (from...max(from, r.week)).map { (w: Int) -> Double in GovInflation.index(supply, atWeek: w) }
        let seat: PresidentSeat? = live
            ? server.map { (s: ServerElection) -> PresidentSeat in PresidentSeat.server(s, isMe: isMe) }
            : PresidentSeat.local(r, trades: { (id: String) -> String in e.data.catalog.trades[id]?.name ?? id })
        var failure: String?
        if case .failed(let why) = phase { failure = why }
        return WorldOverviewSummary(
            date: CivicWords.date(r.week),
            balance: r.gov.treasury.balance,
            supply: supply.total,
            inflation: supply.mints.isEmpty ? "None" : CivicWords.pct1((supply.total - supply.base) / supply.base),
            priceLevel: e.state.economy.inflationIndex,
            donateLine: "A gift to the treasury. It buys nothing.",
            electionLine: electionLine(r, live: live, server: server),
            deskLine: live ? (country?.isPresident == true ? "You hold the office." : "The rates of your country.")
                           : (r.isPresident ? "You hold the office." : "Rates and price support."),
            recordLine: "Convictions and the public watchlist.",
            transfer: pol.transferTax,
            gains: pol.gainsTax,
            transferFraction: (pol.transferTax - tr.lowerBound) / (tr.upperBound - tr.lowerBound),
            gainsFraction: (pol.gainsTax - gr.lowerBound) / (gr.upperBound - gr.lowerBound),
            transferText: CivicWords.pct1(pol.transferTax),
            gainsText: CivicWords.pct1(pol.gainsTax),
            rateNote: rateNote(pol, r: r, live: live),
            failure: failure,
            seat: seat,
            mints: Array(supply.mints.reversed()).map { (m: GovMint) -> Mint in
                Mint(id: m.id, reason: m.reason, date: CivicWords.date(m.week), amount: "+" + r.cur.tidyShort(m.amount))
            },
            flows: r.gov.treasury.entries.prefix(5).map { (t: GovTreasuryEntry) -> Flow in
                Flow(id: t.id, kind: CivicWords.treasuryKind(t.kind), amount: t.amount)
            },
            priceSeries: series.count > 1 ? series : [1, 1],
            extra: (series.last ?? 1) - 1,
            currency: r.cur,
            saveID: GameStore.saveID(e.state))
    }

    private static func electionLine(_ r: WorldRead, live: Bool, server: ServerElection?) -> String {
        if live {
            guard let s = server else { return "Opening the shared world." }
            guard let el = s.election, el.status != "closed" else { return s.president == nil ? "No vote under way." : "Next vote when the term ends." }
            return el.status == "nomination" ? "Nominations are open." : "Voting is open."
        }
        guard let el = r.gov.election, el.status != .closed else { return r.gov.office == nil ? "No vote under way." : "Next vote when the term ends." }
        switch el.status {
        case .nomination: return "Nominations are open."
        case .voting: return "Voting is open."
        default: return "Counted. The winner takes office."
        }
    }

    private static func rateNote(_ pol: GovPolicy, r: WorldRead, live: Bool) -> String {
        if live { return "A rate moves one point at a time. The country's president sets it, the same for every player." }
        let base: String = "A rate moves one point at a time, and not more often than every \(GovPolicy.changeGapWeeks) weeks."
        guard let last = pol.lastChangeWeek else { return base }
        let left: Int = GovPolicy.changeGapWeeks - (r.week - last)
        return left > 0 ? base + " Next change possible in \(CivicWords.weeks(left))." : base
    }
}

struct WorldOverview: View {
    var e: GameEngine
    var r: WorldRead
    var open: (WorldRoom) -> Void
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var world = ServerWorldStore.shared
    @State private var summary: WorldOverviewSummary?
    @State private var showAllMints = false
    @State private var seenTreasury: Double
    @State private var rings: [Double]

    init(e: GameEngine, r: WorldRead, open: @escaping (WorldRoom) -> Void) {
        self.e = e
        self.r = r
        self.open = open
        let id: String = GameStore.saveID(e.state)
        _seenTreasury = State(initialValue: UserDefaults.standard.object(forKey: "world.treasurySeen." + id) as? Double ?? 0)
        _rings = State(initialValue: UserDefaults.standard.object(forKey: "world.ratesSeen." + id) as? [Double] ?? [0, 0])
    }

    private var live: Bool { world.isLive(online) }

    var body: some View {
        MBScroll {
            if let s = summary { content(s) }
        }
        .task(id: WorldOverviewKey(revision: store.revision, server: world.state, country: world.country, live: live)) {
            let s: WorldOverviewSummary = WorldOverviewSummary.make(
                e: e, r: r, live: live, server: world.state, country: world.country, phase: world.phase,
                isMe: { (id: String) -> Bool in world.isMe(id, online) })
            summary = s
            withAnimation(MBMotion.gauge) { rings = [s.transferFraction, s.gainsFraction] }
            try? await Task.sleep(for: .seconds(1))
            UserDefaults.standard.set(s.balance, forKey: "world.treasurySeen." + s.saveID)
            UserDefaults.standard.set([s.transferFraction, s.gainsFraction], forKey: "world.ratesSeen." + s.saveID)
        }
        .accessibilityIdentifier("world-overview")
    }

    @ViewBuilder private func content(_ s: WorldOverviewSummary) -> some View {
        hero(s)
        rooms(s)
        shadowStrip
        ratesCard(s)
        if let seat = s.seat { seatBlock(seat) }
        inflationCard(s)
        pricesCard(s)
        flowsCard(s)
    }

    private func line(_ room: WorldRoom, _ s: WorldOverviewSummary) -> String {
        switch room {
        case .donate: return s.donateLine
        case .election: return s.electionLine
        case .president: return s.deskLine
        case .record: return s.recordLine
        case .shadow: return room.subtitle
        }
    }

    private func hero(_ s: WorldOverviewSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack {
                Text("The treasury").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                Text(s.date).mbText(.caption, color: MB.inkSoft)
            }
            MBRollingFigure(value: s.balance, currency: s.currency, role: .heroFigure, kind: .amount, start: .value(seenTreasury))
            HStack(spacing: MB.Space.s) {
                stat("In circulation") { MBMoney(amount: s.supply, currency: s.currency, role: .cardFigure) }
                stat("Inflation so far") { Text(s.inflation).mbText(.cardFigure) }
                stat("Price level") {
                    MBRollingFigure(value: s.priceLevel, format: { (v: Double) -> String in String(format: "%.3f", v) }, start: .zero)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
    }

    private func stat<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.micro, color: MB.inkFaint).lineLimit(1).minimumScaleFactor(0.8)
            value()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
    }

    private func rooms(_ s: WorldOverviewSummary) -> some View {
        let list: [WorldRoom] = [.donate, .election, .president, .record]
        let items: [MBGridItem] = list.enumerated().map { (i: Int, w: WorldRoom) -> MBGridItem in
            MBGridItem(id: w.rawValue, span: .half, kind: .half, priority: i)
        }
        return MBCardGrid(items: items) { (item: MBGridItem) in
            if let w = WorldRoom(rawValue: item.id) {
                CivicRoomTile(room: w, line: line(w, s)) { open(w) }
            }
        }
    }

    private var shadowStrip: some View {
        Button {
            MBHaptics.play(.tick)
            open(.shadow)
        } label: {
            HStack(spacing: MB.Space.m) {
                ZStack {
                    Circle().fill(MB.well)
                    MBIconView(.warning, size: MB.Icon.m, color: MBAccent.shadow.color)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Off the books").mbText(.cardTitle).mbTravelSource(id: "name-" + WorldRoom.shadow.zoomID, text: "Off the books")
                    Text("Crimes, and what they cost when found out").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .modifier(WorldZoomSource(id: WorldRoom.shadow.zoomID))
        .accessibilityLabel("Off the books")
        .accessibilityHint("Crimes, and what they cost when found out")
        .accessibilityIdentifier("world-tile-shadow")
    }

    @ViewBuilder private func ratesCard(_ s: WorldOverviewSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Tax rates").mbText(.cardTitle)
            if live && world.country == nil {
                if let why = s.failure {
                    Text(why).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { @MainActor in await world.refresh(store: store, force: true) } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                } else {
                    HStack(spacing: MB.Space.gutter) {
                        MBSkeletonCard(kind: .half)
                        MBSkeletonCard(kind: .half)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    dial(rings[0], "Transfer tax", s.transferText, "on money moved")
                    dial(rings[1], "Gains tax", s.gainsText, "on profit made")
                }
                Text(s.rateNote).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func dial(_ value: Double, _ label: String, _ centre: String, _ note: String) -> some View {
        VStack(spacing: MB.Space.xs) {
            MBRingGauge(value: value, label: label, tone: .brass, size: .s96, centreText: centre)
            Text(note).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }

    private func seatBlock(_ seat: PresidentSeat) -> some View {
        VStack(spacing: MB.Space.m) {
            PresidentSeatCard(seat: seat, large: false)
            if seat.vacantLine != nil {
                Button("Go to the election") { open(.election) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
        }
    }

    private func inflationCard(_ s: WorldOverviewSummary) -> some View {
        let shown: [WorldOverviewSummary.Mint] = showAllMints ? s.mints : Array(s.mints.prefix(4))
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Inflation").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                if s.mints.count > 4 {
                    Button(showAllMints ? "Show fewer" : "Show all \(s.mints.count)") {
                        withAnimation(MBMotion.enter) { showAllMints.toggle() }
                    }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                }
            }
            if s.mints.isEmpty {
                Text("No new money has been added. The supply is as it began.").mbText(.body, color: MB.inkSoft)
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { (i: Int, m: WorldOverviewSummary.Mint) in
                    MBRow(title: m.reason, subtitle: m.date) {
                        Text(m.amount).mbText(.rowFigure, color: MB.caution)
                    }
                    .transition(.opacity.combined(with: .offset(y: 8)).animation(MBMotion.enter.delay(Double(max(0, i - 4)) * MBMotion.stagger)))
                }
            }
            Text("Every addition to the money supply is public and stays on this record for good. One addition is at most 5% of the supply, and 15% in 12 weeks.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func pricesCard(_ s: WorldOverviewSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Prices").mbText(.cardTitle)
            HStack(alignment: .bottom, spacing: MB.Space.l) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Added by new money").mbText(.caption, color: MB.inkFaint)
                    MBRollingFigure(value: s.extra * 100, format: { (v: Double) -> String in String(format: "%.1f%%", v) },
                                    tint: s.extra > 0.0005 ? MB.caution : nil, start: .zero)
                }
                MBSparkline(points: s.priceSeries, tone: .neutral).frame(height: 54)
            }
            Text("New money in circulation drives inflation: prices rise \(GovInflation.lagWeeks) weeks later, over \(GovInflation.spread) weeks. Nothing brings prices back down.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func flowsCard(_ s: WorldOverviewSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Treasury, latest").mbText(.cardTitle)
            if s.flows.isEmpty {
                Text("No money has moved yet.").mbText(.body, color: MB.inkSoft)
            } else {
                ForEach(s.flows) { (f: WorldOverviewSummary.Flow) in
                    MBRow(title: f.kind) {
                        MBMoney(amount: f.amount, currency: s.currency, role: .rowFigure, kind: .change)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
