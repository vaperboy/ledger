import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

/// What the player's startups and startup shares are worth, counted once each: their own startups by their share of the
/// company, shares in players' startups by what they would sell for, and stakes backed before pitches were retired.
struct StartupsFigures {
    var cur: Currency
    var founded: [Startups.Founded]
    var stakes: [Startups.Stake]
    var holdings: [(holding: CrowdHolding, startup: CrowdStartup)]
    var total: Double = 0
    var invested: Double = 0
    var gain: Double = 0
    var shortRunway: Int = 0
    var readyToLaunch: Int = 0

    @MainActor init(_ e: GameEngine, market: StartupMarketStore) {
        cur = e.homeCurrency
        founded = e.foundedStartups.filter { (f: Startups.Founded) -> Bool in f.live }
        stakes = e.startupStakes.filter { (s: Startups.Stake) -> Bool in s.live }
        holdings = market.service.myHoldings().compactMap { (h: CrowdHolding) -> (holding: CrowdHolding, startup: CrowdStartup)? in
            market.service.startup(h.startupID).map { (s: CrowdStartup) -> (holding: CrowdHolding, startup: CrowdStartup) in (h, s) }
        }
        let own: Double = founded.reduce(0) { (a: Double, f: Startups.Founded) -> Double in a + f.valuation * f.ownership / 100 }
        let held: Double = stakes.reduce(0) { (a: Double, s: Startups.Stake) -> Double in a + s.value }
        let crowd: Double = holdings.reduce(0) { (a: Double, x: (holding: CrowdHolding, startup: CrowdStartup)) -> Double in
            a + CrowdStartupRules.fairPrice(x.startup, percent: x.holding.percent)
        }
        total = own + held + crowd
        invested = founded.reduce(0) { (a: Double, f: Startups.Founded) -> Double in a + f.invested }
            + stakes.reduce(0) { (a: Double, s: Startups.Stake) -> Double in a + s.invested }
            + holdings.reduce(0) { (a: Double, x: (holding: CrowdHolding, startup: CrowdStartup)) -> Double in a + x.holding.paid }
        gain = total - invested
        shortRunway = founded.filter { (f: Startups.Founded) -> Bool in f.runwayWeeks < 8 }.count
        readyToLaunch = founded.filter { (f: Startups.Founded) -> Bool in f.product?.phase == "ready" }.count
    }

    var isEmpty: Bool { founded.isEmpty && stakes.isEmpty && holdings.isEmpty }

    var parts: String {
        var out: [String] = []
        if !founded.isEmpty { out.append(founded.count == 1 ? "1 startup of your own" : "\(founded.count) startups of your own") }
        let shares: Int = holdings.count + stakes.count
        if shares > 0 { out.append(shares == 1 ? "shares in 1 startup" : "shares in \(shares) startups") }
        return out.joined(separator: " \u{00B7} ")
    }

    var changeLine: String {
        guard invested > 0 else { return "" }
        let pct: Int = Int(saturating: (gain / invested * 100).rounded())
        return (gain >= 0 ? "+" : "\u{2212}") + cur.tidyShort(abs(gain)) + " (" + (pct >= 0 ? "+" : "\u{2212}") + "\(abs(pct))%) on \(cur.tidyShort(invested)) put in"
    }

    var notes: [(text: String, tone: AcctPill.Tone)] {
        var out: [(text: String, tone: AcctPill.Tone)] = []
        if shortRunway > 0 { out.append((shortRunway == 1 ? "1 startup has under 8 weeks of runway" : "\(shortRunway) startups have under 8 weeks of runway", .bad)) }
        if readyToLaunch > 0 { out.append((readyToLaunch == 1 ? "1 product is ready to launch" : "\(readyToLaunch) products are ready to launch", .good)) }
        return out
    }
}

enum StartupSheet: Identifiable, Equatable {
    case found, launch(Int), open(Int), invest(String), buy(String), sell(String), sellStake(Int)
    var id: String {
        switch self {
        case .found: return "found"
        case .launch(let n): return "launch-\(n)"
        case .open(let n): return "open-\(n)"
        case .invest(let s): return "invest-" + s
        case .buy(let s): return "buy-" + s
        case .sell(let s): return "sell-" + s
        case .sellStake(let n): return "sellstake-\(n)"
        }
    }
}

/// One place that builds every startup sheet, so each flow has a single home.
struct StartupSheetContent: View {
    @Environment(GameStore.self) var store
    var sheet: StartupSheet

    var body: some View {
        switch sheet {
        case .found: FoundStartupSheet()
        case .launch(let id):
            if let e = store.engine, let f = e.foundedStartups.first(where: { (x: Startups.Founded) -> Bool in x.id == id }) { StartupLaunchSheet(engine: e, f: f) }
        case .open(let id): OpenToInvestorsSheet(companyID: id)
        case .invest(let id): InvestStartupSheet(startupID: id)
        case .buy(let id): BuySharesSheet(offerID: id)
        case .sell(let id): SellSharesSheet(startupID: id)
        case .sellStake(let id): SellStakeSheet(stakeID: id)
        }
    }
}

/// The Startups tab: the player's own startups, other players' startups to back, and the shares they hold.
struct StartupsView: View {
    enum Part: String, CaseIterable, Hashable { case yours = "Yours", browse = "Browse", shares = "Your shares" }

    @Environment(GameStore.self) var store
    @ObservedObject private var market = StartupMarketStore.shared
    @State private var part: Part = .yours
    @Environment(OnlineSession.self) private var online
    @State private var sheet: StartupSheet?

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: .projects) }, set: { store.setPath($0, for: .projects) })) {
            if let e = store.engine {
                let fig = StartupsFigures(e, market: market)
                VStack(spacing: 0) {
                    AppHeader(title: "Startups", subtitle: "Open one, back other players' and hold shares")
                        .padding(.horizontal, Theme.Space.page).padding(.top, 6).padding(.bottom, Theme.Space.s)
                        .frame(maxWidth: 760).frame(maxWidth: .infinity)
                    SectionTabs(items: Part.allCases, title: { (p: Part) -> String in p.rawValue }, selection: $part)
                        .frame(maxWidth: 760).frame(maxWidth: .infinity)
                    SegmentPager(items: Part.allCases, selection: $part) { (p: Part) in
                        ScrollScreen(top: Theme.Space.m) { content(p, e, fig) }
                            .scrollDismissesKeyboard(.interactively)
                    }
                }
                .id(store.rootToken(.projects))
                .ledgerBackground()
                .toolbar(.hidden, for: .navigationBar)
                .mbPageUnder(.projects)
                .companyRouteDestinations()
                .mbSheet(item: $sheet, title: "", detent: .fit) { (s: StartupSheet) in StartupSheetContent(sheet: s).environment(store).environment(online) }
                .onAppear {
                    market.sync(store)
                    if store.takeVenturesRequest() { part = .yours }
                    if let key = TestHooks.shared.startupsPart {
                        TestHooks.shared.startupsPart = nil
                        part = Part.allCases.first(where: { (p: Part) -> Bool in p.rawValue.lowercased().hasPrefix(key) || (key == "shares" && p == .shares) }) ?? .yours
                    }
                }
                .onChange(of: store.appRequest) { _, _ in if store.takeVenturesRequest() { part = .yours } }
                .onChange(of: store.rootToken(.projects)) { _, _ in part = .yours }
            }
        }
    }

    @ViewBuilder private func content(_ p: Part, _ e: GameEngine, _ fig: StartupsFigures) -> some View {
        if fig.isEmpty && !Gates.isOpen(.ventures, e.state, data: e.data) {
            StartupsLockCard()
        } else {
            switch p {
            case .yours:
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    StartupsHeader(figures: fig, found: { sheet = .found }).coachAnchor(.venturesHeader)
                    YourStartupsSection(engine: e, sheet: $sheet)
                }
            case .browse:
                StartupBrowseSection(sheet: $sheet).coachTopStrip(.venturesBacking, height: 56)
            case .shares:
                StartupSharesSection(engine: e, sheet: $sheet)
            }
        }
    }
}

struct StartupsHeader: View {
    var figures: StartupsFigures
    var found: () -> Void
    @Environment(\.outsidePalette) private var P
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 40

    var body: some View {
        let f: StartupsFigures = figures
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text("Startups and shares").capsLabel(P.inkFaint)
            Text(f.total > 0 ? f.cur.tidyShort(f.total) : "Nothing yet")
                .font(.system(size: heroSize, weight: .medium, design: .serif).monospacedDigit())
                .foregroundStyle(P.ink)
                .lineLimit(2).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            if !f.changeLine.isEmpty {
                Text(f.changeLine).textStyle(.body, tint: P.change(f.gain), numeric: true)
            }
            if !f.parts.isEmpty {
                Text(f.parts).textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(f.notes.enumerated()), id: \.offset) { item in
                AcctPill(text: item.element.text, tone: item.element.tone)
            }
            Button("Open a startup", action: found).buttonStyle(PrimaryButtonStyle(size: .compact))
                .coachAnchor(.venturesFound)
                .accessibilityIdentifier("startups-found")
                .padding(.top, Theme.Space.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StartupsLockCard: View {
    @Environment(GameStore.self) var store

    var body: some View {
        let item: UnlockRoadmapItem? = (store.memo("venturesLock") { (g: GameEngine) -> [UnlockRoadmapItem] in
            g.unlockRoadmap().filter { (i: UnlockRoadmapItem) -> Bool in i.id == "gate.ventures" }
        } ?? []).first
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                LedgerGlyph(glyph: Glyph.lock, size: Theme.Icon.medium, tint: Theme.gold)
                Text("Startups open soon").textStyle(.headline)
            }
            Text("Open a startup that other players can back, or back theirs for a share.").textStyle(.body, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text(item?.condition ?? "Keep trading to unlock Startups.").textStyle(.body).fixedSize(horizontal: false, vertical: true)
            ProgressLine(fraction: item?.progress ?? 0, tint: Theme.gold, height: 4)
            Text((item?.detail ?? "").isEmpty ? "A quarter is three closed months that add up to a profit." : (item?.detail ?? "") + ". A quarter is three closed months that add up to a profit.")
                .textStyle(.caption).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("startups-lock")
    }
}
