import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

struct StartupsNote: Equatable, Sendable {
    var text: String
    var bad: Bool
}

struct StartupsSummary: ScreenSummary {
    var currency: Currency
    var isEmpty: Bool
    var hasLive: Bool
    var total: Double
    var invested: Double
    var gain: Double
    var shortRunway: Int
    var readyToLaunch: Int
    var parts: String
    var changeLine: String
    var notes: [StartupsNote]
    var lockItem: UnlockRoadmapItem?

    @MainActor static func make(_ e: GameEngine, market: StartupMarketStore) -> StartupsSummary {
        let cur: Currency = e.homeCurrency
        let founded: [Startups.Founded] = e.foundedStartups.filter { (f: Startups.Founded) -> Bool in f.live }
        let holdings: [(holding: CrowdHolding, startup: CrowdStartup)] = market.service.myHoldings().compactMap { (h: CrowdHolding) -> (holding: CrowdHolding, startup: CrowdStartup)? in
            market.service.startup(h.startupID).map { (s: CrowdStartup) -> (holding: CrowdHolding, startup: CrowdStartup) in (h, s) }
        }
        let own: Double = founded.reduce(0) { (a: Double, f: Startups.Founded) -> Double in a + f.valuation * f.ownership / 100 }
        let crowd: Double = holdings.reduce(0) { (a: Double, x: (holding: CrowdHolding, startup: CrowdStartup)) -> Double in
            a + CrowdStartupRules.fairPrice(x.startup, percent: x.holding.percent)
        }
        let total: Double = own + crowd
        let invested: Double = founded.reduce(0) { (a: Double, f: Startups.Founded) -> Double in a + f.invested }
            + holdings.reduce(0) { (a: Double, x: (holding: CrowdHolding, startup: CrowdStartup)) -> Double in a + x.holding.paid }
        let gain: Double = total - invested
        let short: Int = founded.filter { (f: Startups.Founded) -> Bool in f.runwayWeeks < 8 }.count
        let ready: Int = founded.filter { (f: Startups.Founded) -> Bool in f.product?.phase == "ready" }.count

        var parts: [String] = []
        if !founded.isEmpty { parts.append(founded.count == 1 ? "1 startup of your own" : "\(founded.count) startups of your own") }
        let shares: Int = holdings.count
        if shares > 0 { parts.append(shares == 1 ? "shares in 1 startup" : "shares in \(shares) startups") }

        var notes: [StartupsNote] = []
        if short > 0 { notes.append(StartupsNote(text: short == 1 ? "1 startup has under 8 weeks of runway" : "\(short) startups have under 8 weeks of runway", bad: true)) }
        if ready > 0 { notes.append(StartupsNote(text: ready == 1 ? "1 product is ready to launch" : "\(ready) products are ready to launch", bad: false)) }

        var changeLine: String = ""
        if invested > 0 {
            let pct: Int = Int(saturating: (gain / invested * 100).rounded())
            changeLine = (gain >= 0 ? "+" : "\u{2212}") + cur.short(abs(gain)) + " (" + (pct >= 0 ? "+" : "\u{2212}") + "\(abs(pct))%) on \(cur.short(invested)) put in"
        }
        let isEmpty: Bool = founded.isEmpty && holdings.isEmpty
        let lock: UnlockRoadmapItem? = e.unlockRoadmap().first { (i: UnlockRoadmapItem) -> Bool in i.id == "gate.ventures" }
        return StartupsSummary(currency: cur, isEmpty: isEmpty, hasLive: !founded.isEmpty, total: total, invested: invested, gain: gain, shortRunway: short,
                               readyToLaunch: ready, parts: parts.joined(separator: " \u{00B7} "), changeLine: changeLine, notes: notes,
                               lockItem: lock)
    }
}

struct StartupsKey: Hashable {
    var revision: Int
    var market: Int
}

enum StartupSheet: Identifiable, Equatable {
    case found, launch(Int), open(Int), invest(String), buy(String), sell(String)
    var id: String {
        switch self {
        case .found: return "found"
        case .launch(let n): return "launch-\(n)"
        case .open(let n): return "open-\(n)"
        case .invest(let s): return "invest-" + s
        case .buy(let s): return "buy-" + s
        case .sell(let s): return "sell-" + s
        }
    }

    var detent: MBSheetDetent {
        switch self {
        case .found, .invest: return .full
        default: return .fit
        }
    }
}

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
        }
    }
}

struct StartupsView: View {
    enum Part: String, CaseIterable, Hashable { case yours = "Yours", browse = "Browse", shares = "Your shares" }

    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    @State private var part: Part = .yours
    @State private var sheet: StartupSheet?
    @State private var summary: StartupsSummary?
    @State private var listings: [Int: CrowdStartup] = [:]

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: .projects) }, set: { store.setPath($0, for: .projects) })) {
            if let e = store.engine {
                VStack(spacing: MB.Space.s) {
                    if showsSignIn(e) {
                        StartupsSignInCard()
                            .padding(.horizontal, MB.Space.page)
                    }
                    MBSegmented(selection: $part, items: Part.allCases, title: { (p: Part) -> String in p.rawValue }, style: .tabs, label: "Startups")
                        .padding(.horizontal, MB.Space.page)
                    MBPager(items: Part.allCases, selection: $part) { (p: Part) in
                        MBScroll { content(p, e) }
                            .scrollDismissesKeyboard(.interactively)
                    }
                }
                .mbScreen(title: "Startups", showsBack: false)
                .overlay(alignment: .top) {
                    Color.clear.frame(height: 88).allowsHitTesting(false).coachAnchor(.appHeader, enabled: store.tab == .projects)
                }
                .mbTabLive()
                .companyRouteDestinations()
                .mbSheet(item: $sheet, title: { _ in "" }, detent: sheet?.detent ?? .fit) { (s: StartupSheet) in StartupSheetContent(sheet: s).environment(store).environment(online) }
                .task(id: StartupsKey(revision: store.revision, market: market.revision)) {
                    summary = StartupsSummary.make(e, market: market)
                    var found: [Int: CrowdStartup] = [:]
                    for f in e.foundedStartups where f.live { if let l = market.listing(companyID: f.id) { found[f.id] = l } }
                    listings = found
                }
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

    private func showsSignIn(_ e: GameEngine) -> Bool {
        guard let s = summary, !online.isSignedIn || online.needsApple else { return false }
        return !(s.isEmpty && !Gates.isOpen(.ventures, e.state, data: e.data))
    }

    @ViewBuilder private func content(_ p: Part, _ e: GameEngine) -> some View {
        if let s = summary {
            if s.isEmpty && !Gates.isOpen(.ventures, e.state, data: e.data) {
                StartupsLockCard(item: s.lockItem)
            } else {
                switch p {
                case .yours:
                    if online.isSignedIn && !online.needsApple {
                        if !s.isEmpty { StartupsHeader(summary: s, found: { sheet = .found }) }
                        YourStartupsSection(engine: e, listings: listings, sheet: $sheet)
                    } else if e.foundedStartups.contains(where: { (f: Startups.Founded) -> Bool in f.live }) {
                        YourStartupsSection(engine: e, listings: listings, sheet: $sheet)
                    } else {
                        MBEmptyState.nothingYet(title: "Sign in to open a startup.").mbCard()
                    }
                case .browse:
                    if online.isSignedIn && !online.needsApple {
                        StartupBrowseSection(sheet: $sheet)
                    } else {
                        MBEmptyState.nothingYet(title: "Sign in to see other players' startups.").mbCard()
                    }
                case .shares:
                    if online.isSignedIn && !online.needsApple {
                        StartupSharesSection(engine: e, onBrowse: { part = .browse })
                    } else {
                        MBEmptyState.nothingYet(title: "Sign in to hold shares.").mbCard()
                    }
                }
            }
        } else {
            MBSkeletonCard(kind: .hero)
            MBSkeletonCard(kind: .strip)
            MBSkeletonCard(kind: .strip)
        }
    }
}

struct StartupsSignInCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Sign in to use startups").mbText(.cardTitle)
            Text("Founders and investors are other players. Sign in with Apple, one Apple ID per account.").mbText(.caption, color: MB.inkSoft)
            SignInButtons(appleOnly: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("startups-sign-in")
    }
}

struct StartupsHeader: View {
    var summary: StartupsSummary
    var found: () -> Void

    var body: some View {
        let s: StartupsSummary = summary
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if s.total > 0 {
                MBHeroFigure(label: "Startups and shares", amount: s.total, currency: s.currency, delta: s.gain,
                             deltaCaption: "on \(s.currency.short(s.invested)) put in")
            } else {
                Text("Startups and shares").mbText(.overline, color: MB.inkFaint)
            }
            if !s.parts.isEmpty {
                Text(s.parts).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(s.notes.enumerated()), id: \.offset) { item in
                MBStatusPill(text: item.element.text, state: item.element.bad ? .bad : .live)
            }
            if s.hasLive {
                Button("Open a startup", action: found)
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("startups-found")
                    .padding(.top, MB.Space.xs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
    }
}

struct StartupsLockCard: View {
    var item: UnlockRoadmapItem?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBLockedCard(title: "Startups", requirement: item?.condition ?? "Keep trading to unlock Startups.", progress: item?.progress ?? 0)
            Text((item?.detail ?? "").isEmpty ? "A quarter is three closed months that add up to a profit." : (item?.detail ?? "") + ". A quarter is three closed months that add up to a profit.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("startups-lock")
    }
}
