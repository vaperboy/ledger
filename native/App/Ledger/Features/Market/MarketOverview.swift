import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum MarketSignalTone: Hashable { case threat, opportunity, neutral }

struct MarketOverviewSummary: ScreenSummary {
    var share: Double?
    var lines: [MarketUI.CompanyLine]
    var bestRank: String
    var movers: [MarketUI.Mover]
    var opportunities: [MarketUI.Signal]
    var threats: [MarketUI.Signal]
    var markets: [CompetitorMarket]
    var analyst: AnalystSummary?
    var companyTypes: [Int: String]

    static func make(_ e: GameEngine) -> MarketOverviewSummary {
        let lines: [MarketUI.CompanyLine] = MarketData.companyLines(e)
        let best: MarketUI.CompanyLine? = lines.filter { (l: MarketUI.CompanyLine) -> Bool in l.rank != nil }
            .min { (a: MarketUI.CompanyLine, b: MarketUI.CompanyLine) -> Bool in (a.rank ?? 99) < (b.rank ?? 99) }
        let ranked: String = best.map { (l: MarketUI.CompanyLine) -> String in "#\(l.rank ?? 0) of \(l.players) in \(l.trade.lowercased()), \(l.city)" } ?? ""
        var types: [Int: String] = [:]
        for l in lines { types[l.id] = e.state.company(l.id)?.type ?? "" }
        return MarketOverviewSummary(share: MarketData.combinedShare(e), lines: lines, bestRank: ranked, movers: MarketData.movers(e),
                                     opportunities: MarketData.opportunities(e), threats: MarketData.threats(e), markets: CompetitorMarket.mine(e),
                                     analyst: AnalystSummary.make(e), companyTypes: types)
    }
}

struct MarketOverviewPage: View {
    @Environment(GameStore.self) var store
    var open: (MarketRoute) -> Void
    @State private var introSeen = UserDefaults.standard.bool(forKey: MarketApp.introSeenKey)
    @State private var ticket: MarketOrderKind?

    var body: some View {
        if let s = store.summary("market.overview", { MarketOverviewSummary.make($0) }), let e = store.engine {
            MBScroll {
                if !introSeen { intro }
                hero(s)
                PlayerCompetitorsSection(markets: s.markets)
                if !s.lines.isEmpty { companies(s) }
                movers(s.movers, e.homeCurrency)
                signals("Opportunities", s.opportunities)
                signals("Threats", s.threats)
                analyst(s.analyst)
            }
            .mbSheet(item: $ticket, detent: .full) { (k: MarketOrderKind) in MarketOrderTicket(kind: k).environment(store) }
        }
    }

    private var intro: some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.chartUp, size: 18, color: MB.brass)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
            Text("Prices move at each day's close. A data analyst measures your share.").mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Button("Got it") {
                UserDefaults.standard.set(true, forKey: MarketApp.introSeenKey)
                withAnimation(MBMotion.exit) { introSeen = true }
            }
            .buttonStyle(MBQuietButtonStyle())
        }
        .padding(.horizontal, MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: 64)
        .mbCard()
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    @ViewBuilder private func hero(_ s: MarketOverviewSummary) -> some View {
        if s.lines.isEmpty {
            MBEmptyState(drawing: .chartUp, title: "No market yet. Open a company to enter one.")
        } else {
            HStack(spacing: MB.Space.m) {
                MBRingGauge(value: s.share ?? 0, label: "Your share of your markets", tone: .brass, size: .s96, centre: centre(s.share))
                    .animation(MBMotion.resolved(.gauge), value: s.share)
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(s.share == nil ? "Your markets" : "Your share of your markets").mbText(.cardTitle, color: MB.ink)
                    if !s.bestRank.isEmpty { Text(s.bestRank).mbText(.caption, color: MB.inkSoft) }
                    if s.share == nil {
                        Text("Share unknown. Hire a data analyst to measure it.").mbText(.caption, color: MB.inkSoft)
                        Button("Hire") { open(.dataAnalyst) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("market-overview-hero")
        }
    }

    private func centre(_ share: Double?) -> String {
        guard let share else { return "?" }
        return share < 0.001 ? "Under 0.1%" : NumberStyle.home.percent(share, decimals: share < 0.1 ? 1 : 0)
    }

    private func companies(_ s: MarketOverviewSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your companies").mbText(.cardTitle, color: MB.ink)
            VStack(spacing: 0) {
                ForEach(Array(s.lines.enumerated()), id: \.element.id) { (pair: (offset: Int, element: MarketUI.CompanyLine)) in
                    if pair.offset > 0 { separator }
                    Button { open(.company(pair.element.id)) } label: { companyRow(pair.element, type: s.companyTypes[pair.element.id] ?? "") }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("market-company-\(pair.element.id)")
                }
            }
            .padding(.horizontal, MB.Space.m)
            .mbCard()
        }
    }

    private var separator: some View {
        Rectangle().fill(MB.hair).frame(height: 1).padding(.leading, MBRowMetrics.separatorInset)
    }

    private func companyRow(_ l: MarketUI.CompanyLine, type: String) -> some View {
        let rank: String = l.rank.map { (r: Int) -> String in "#\(r) of \(l.players)" } ?? "\(l.players) in the market"
        var notes: [String] = []
        if let g = l.priceGap { notes.append(abs(g) < 0.03 ? "price as market" : "price " + MarketFormat.percent(g, decimals: 0)) }
        if let r = l.ratingGap { notes.append("\u{2605} " + NumberStyle.home.number(r, decimals: 1, signed: true)) }
        let subtitle: String = ["\(l.trade) \u{00B7} \(l.city) \u{00B7} \(rank)", notes.joined(separator: " \u{00B7} ")].filter { !$0.isEmpty }.joined(separator: "\n")
        return MBRow(title: l.name, subtitle: subtitle, chevron: true, leading: {
            MBArt(.file("trade." + type))
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                if let share = l.share {
                    MBRollingFigure(value: share, format: { (v: Double) -> String in NumberStyle.home.percentPoints(v * 100, decimals: 1) }, start: .zero)
                } else {
                    Text("Not measured").mbText(.caption, color: MB.inkSoft)
                }
                if let t = l.trend { MBPill(text: MarketFormat.points(t), direction: t > 0.05 ? .up : (t < -0.05 ? .down : .flat)) }
            }
        })
    }

    @ViewBuilder private func movers(_ list: [MarketUI.Mover], _ cur: Currency) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Movers this week").mbText(.cardTitle, color: MB.ink)
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { (pair: (offset: Int, element: MarketUI.Mover)) in
                        if pair.offset > 0 { separator }
                        moverRow(pair.element, cur)
                    }
                }
                .padding(.horizontal, MB.Space.m)
                .mbCard()
            }
        }
    }

    private func moverRow(_ m: MarketUI.Mover, _ cur: Currency) -> some View {
        let change: String = m.points ? MarketFormat.points(m.change) : MarketFormat.percent(m.change)
        let up: Bool = m.change >= 0
        return MBRow(title: m.title, subtitle: m.detail, leading: {
            MBIconView(up ? .arrowUpRight : .chartDown, size: 18, color: up ? MB.gain : MB.loss)
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                MBPill(text: change, direction: up ? .up : .down)
                if let a = m.amount { MBMoney(amount: a, currency: cur, role: .rowFigure, kind: .change) }
            }
        })
    }

    @ViewBuilder private func signals(_ title: String, _ list: [MarketUI.Signal]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(title).mbText(.cardTitle, color: MB.ink)
                ForEach(list) { (s: MarketUI.Signal) in
                    MarketSignalCard(signal: s) { follow(s.target) }
                }
            }
        }
    }

    private func analyst(_ a: AnalystSummary?) -> some View {
        Button { open(.dataAnalyst) } label: {
            MBRow(title: "Data analyst", chevron: true, leading: {
                if let a, let face = a.faceKey {
                    MBPortrait(face: .face(face), name: a.name, mood: nil, size: .s, label: a.name, ring: .none)
                } else {
                    MBIconView(.person, size: 20, color: MB.inkSoft)
                }
            }, trailing: {
                Text(a == nil ? "Hire" : "Hired").mbText(.caption, color: MB.inkSoft)
            })
            .padding(.horizontal, MB.Space.m)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("market-data-analyst")
    }

    private func follow(_ t: MarketUI.Signal.Target) {
        switch t {
        case .rival(let c, _): store.openCompany(c, section: .market)
        case .company(let id): open(.company(id))
        case .asset(let id): ticket = .buyAsset(assetID: id)
        case .country(let code): open(.country(code))
        case .nothing: break
        }
    }
}

struct MarketSignalCard: View {
    var signal: MarketUI.Signal
    var action: () -> Void
    @Environment(\.mbMotion) private var motion
    @State private var breathe = false
    @State private var tagShown = false

    private var tint: Color {
        switch signal.tone {
        case .threat: return MB.loss
        case .opportunity: return MB.brass
        case .neutral: return MB.inkSoft
        }
    }

    private var opens: Bool { signal.target != MarketUI.Signal.Target.nothing }

    private var forSale: Bool {
        if case .rival = signal.target, signal.tone == .opportunity { return true }
        return false
    }

    private var edgeOpacity: Double { motion.decorates ? (breathe ? 0.7 : 0.3) : 0.5 }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBIconView(MBIcon(path: signal.glyph) ?? .chartUp, size: 18, color: tint)
                    .frame(width: 36, height: 36)
                    .mbWell(radius: 18)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(signal.title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(signal.detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if opens { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .overlay {
                if signal.tone == .threat {
                    RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                        .stroke(MB.loss, lineWidth: 1.5)
                        .opacity(edgeOpacity)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topTrailing) {
                if forSale && tagShown {
                    MBStatusPill(text: "For sale", state: .mark).padding(MB.Space.s).transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBPressStyle())
        .disabled(!opens)
        .accessibilityIdentifier("market-signal-\(signal.id)")
        .onAppear {
            withAnimation(MBMotion.enter) { tagShown = true }
            if signal.tone == .threat && MBAmbient.shared.loops {
                withAnimation(MBMotion.breathe(4.2)) { breathe = true }
            }
        }
    }
}
