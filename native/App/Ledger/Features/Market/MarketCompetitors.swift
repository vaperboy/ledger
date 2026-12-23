import SwiftUI
import GameCore
import Simulation

struct CompetitorMarket: Hashable, Identifiable {
    var trade: String
    var city: String
    var countryCode: String
    var computers: [PlayerCompetitor] = []
    var id: String { [trade, city, countryCode].joined(separator: "|") }

    static func mine(_ e: GameEngine) -> [CompetitorMarket] {
        var seen: Set<String> = []
        return e.state.companies.filter { (co: Company) -> Bool in co.status.isLive }.compactMap { (co: Company) -> CompetitorMarket? in
            let m = CompetitorMarket(trade: e.tradeName(co), city: e.cityName(co), countryCode: co.countryCode, computers: computerPlayers(e, co))
            return seen.insert(m.id).inserted ? m : nil
        }
    }

    private static func computerPlayers(_ e: GameEngine, _ co: Company) -> [PlayerCompetitor] {
        e.competitorRows(co).filter { (r: CompetitorRow) -> Bool in r.isComputer }.map { (r: CompetitorRow) -> PlayerCompetitor in
            PlayerCompetitor(id: "\(r.playerID)|\(r.companyName)", name: r.companyName, trade: e.tradeName(co), city: e.cityName(co), countryCode: co.countryCode,
                             health: r.health, sameCity: true, priceLevel: r.priceLevel, staff: r.staff,
                             owner: PlayerCompetitor.Owner(id: r.playerID, code: "", displayName: r.ownerName, avatarColour: AvatarCatalog.colour(for: r.ownerName)),
                             companyKey: nil)
        }
    }
}

extension PlayerCompetitor {
    var isComputer: Bool { owner?.id.hasPrefix("cp-") == true }
}

private struct CompetitorLoad: Hashable {
    var markets: [CompetitorMarket]
    var signedIn: Bool
}

struct PlayerCompetitorsSection: View {
    var markets: [CompetitorMarket]
    @Environment(OnlineSession.self) private var online
    @State private var lists: [String: [PlayerCompetitor]] = [:]
    @State private var loaded = false
    @State private var fromCache = false
    @State private var expanded: Set<String> = []

    private static let shown = 6

    private var hasRivals: Bool {
        markets.contains { (m: CompetitorMarket) -> Bool in !m.computers.isEmpty }
            || lists.values.contains { (l: [PlayerCompetitor]) -> Bool in l.contains { (c: PlayerCompetitor) -> Bool in c.sameCity } }
    }

    var body: some View {
        if !markets.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Competing players").mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    if fromCache, hasRivals { Text("Last seen online").mbText(.caption, color: MB.inkFaint) }
                }
                if !loaded {
                    MBSkeletonCard(kind: .strip)
                    MBSkeletonCard(kind: .strip)
                } else if hasRivals {
                    ForEach(markets) { (m: CompetitorMarket) in market(m) }
                } else if fromCache || !online.isSignedIn {
                    offlineBanner
                } else {
                    MBEmptyState.nothingYet(title: emptyTitle)
                }
            }
            .task(id: CompetitorLoad(markets: markets, signedIn: online.isSignedIn)) { await load() }
        }
    }

    private var offlineBanner: some View {
        HStack(spacing: MB.Space.m) {
            Text(emptyTitle).mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity)
        .mbCard()
        .accessibilityIdentifier("competitors-offline")
    }

    private var emptyTitle: String {
        if !online.isSignedIn { return "Sign in to see the other players in your markets." }
        if fromCache { return "Other players' companies show when you are online." }
        return "No other player runs a company in your markets yet."
    }

    @ViewBuilder private func market(_ m: CompetitorMarket) -> some View {
        let list: [PlayerCompetitor] = (lists[m.id] ?? []).filter { (c: PlayerCompetitor) -> Bool in c.sameCity } + m.computers
        if !list.isEmpty {
            let open: Bool = expanded.contains(m.id)
            let visible: [PlayerCompetitor] = open ? list : Array(list.prefix(Self.shown))
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("\(m.trade) in \(m.city)").mbText(.caption, color: MB.inkFaint)
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { (pair: (offset: Int, element: PlayerCompetitor)) in
                        if pair.offset > 0 {
                            Rectangle().fill(MBInk(MB.hair)).frame(height: 1).padding(.leading, MBRowMetrics.separatorInset)
                        }
                        row(pair.element)
                            .transition(.opacity.combined(with: .offset(y: 6)).animation(MBMotion.enter.delay(Double(max(pair.offset - Self.shown, 0)) * MBMotion.stagger)))
                    }
                }
                .padding(.horizontal, MB.Space.m)
                .mbCard()
                if list.count > Self.shown {
                    Button(open ? "Show fewer" : "Show all \(list.count)") {
                        withAnimation(MBMotion.enter) { if open { expanded.remove(m.id) } else { expanded.insert(m.id) } }
                    }
                    .buttonStyle(MBQuietButtonStyle())
                }
            }
        }
    }

    @ViewBuilder private func row(_ c: PlayerCompetitor) -> some View {
        if c.isComputer || (c.owner != nil && c.companyKey != nil) {
            NavigationLink { CompetitorCompanyPage(company: c).mbPhoneStyle(PhoneApp.market.look) } label: { rowBody(c, chevron: true) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("competitor-\(c.id)")
        } else if let o = c.owner {
            NavigationLink { PlayerProfileView(playerID: o.id, knownName: o.displayName) } label: { rowBody(c, chevron: true) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("competitor-\(c.id)")
        } else {
            rowBody(c, chevron: false)
        }
    }

    private func rowBody(_ c: PlayerCompetitor, chevron: Bool) -> some View {
        let who: String = c.owner?.displayName ?? "Owner keeps to themselves"
        let size: String = Self.sizeWord(c.staff)
        let identity: CompanyIdentity = CompanyIdentity.listed(id: c.id, name: c.name, crest: nil, tradeID: "", trade: c.trade, city: c.city, ownerName: who,
                                                               standing: CompanyStanding(health: c.health))
        return CompanyRow(identity: identity, detail: who + " \u{00B7} " + c.health.title) {
            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                MBPill(text: Self.priceWord(c.priceLevel), direction: .flat)
                if !size.isEmpty { Text(size).mbText(.caption, color: MB.inkSoft) }
            }
            if chevron { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
        }
    }

    static func priceWord(_ level: Int) -> String { level < 0 ? "Cheaper" : (level > 0 ? "Dearer" : "Market price") }

    static func sizeWord(_ staff: Int) -> String {
        if staff <= 0 { return "" }
        let size: String = staff < 5 ? "Small" : (staff < 20 ? "Mid-sized" : "Large")
        return size + " \u{00B7} " + (staff == 1 ? "1 staff" : "\(staff) staff")
    }

    private func load() async {
        let service = online.service
        let wanted: [CompetitorMarket] = online.isSignedIn ? markets : []
        let found: [(String, [PlayerCompetitor]?)] = await withTaskGroup(of: (String, [PlayerCompetitor]?).self) { group in
            for m in wanted {
                group.addTask {
                    let list: [PlayerCompetitor]? = try? await service.marketCompetitors(trade: m.trade, city: m.city, countryCode: m.countryCode)
                    return (m.id, list)
                }
            }
            var out: [(String, [PlayerCompetitor]?)] = []
            for await r in group { out.append(r) }
            return out
        }
        var next: [String: [PlayerCompetitor]] = [:]
        var cached = false
        for m in markets {
            if let live = found.first(where: { (r: (String, [PlayerCompetitor]?)) -> Bool in r.0 == m.id })?.1 {
                CompetitorCache.save(live, trade: m.trade, city: m.city, countryCode: m.countryCode)
                next[m.id] = live
            } else {
                cached = true
                next[m.id] = CompetitorCache.load(trade: m.trade, city: m.city, countryCode: m.countryCode) ?? []
            }
        }
        lists = next
        fromCache = cached
        loaded = true
    }
}

struct CompetitorCompanyPage: View {
    var company: PlayerCompetitor

    var body: some View {
        MBScroll {
            VStack(spacing: 0) {
                MBRow(title: company.trade, subtitle: company.city) {
                    MBPill(text: PlayerCompetitorsSection.priceWord(company.priceLevel), direction: .flat)
                }
                MBHairline()
                MBRow(title: "Health") { Text(company.health.title).mbText(.rowFigure) }
                if company.staff > 0 {
                    MBHairline()
                    MBRow(title: "Size") { Text(PlayerCompetitorsSection.sizeWord(company.staff)).mbText(.rowFigure) }
                }
                if let o = company.owner, company.isComputer {
                    MBHairline()
                    MBRow(title: "Owner", subtitle: o.displayName, leading: {
                        PlayerFace(identity: PlayerIdentity(owner: o), size: 36)
                    })
                } else if let o = company.owner {
                    MBHairline()
                    NavigationLink { PlayerProfileView(playerID: o.id, knownName: o.displayName) } label: {
                        MBRow(title: "Owner", subtitle: o.displayName, chevron: true, leading: {
                            PlayerFace(identity: PlayerIdentity(owner: o), size: 36)
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("rival-owner")
                }
            }
            .padding(.horizontal, MB.Space.m)
            .mbCard()
        }
        .mbScreen(title: company.name, subtitle: company.city)
    }
}
