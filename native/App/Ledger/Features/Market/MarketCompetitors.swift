import SwiftUI
import GameCore
import Simulation

/// One market of the player's: a trade in a city and country.
struct CompetitorMarket: Hashable, Identifiable {
    var trade: String
    var city: String
    var countryCode: String
    var id: String { [trade, city, countryCode].joined(separator: "|") }

    static func mine(_ e: GameEngine) -> [CompetitorMarket] {
        var seen: Set<String> = []
        return e.state.companies.filter { (co: Company) -> Bool in co.status.isLive }.compactMap { (co: Company) -> CompetitorMarket? in
            let m = CompetitorMarket(trade: e.tradeName(co), city: e.cityName(co), countryCode: co.countryCode)
            return seen.insert(m.id).inserted ? m : nil
        }
    }
}

/// Other players' companies in each of the player's markets, nearest first. Offline it shows the last list seen.
struct PlayerCompetitorsSection: View {
    var markets: [CompetitorMarket]
    @Environment(OnlineSession.self) private var online
    @State private var lists: [String: [PlayerCompetitor]] = [:]
    @State private var loaded = false
    @State private var fromCache = false
    @State private var expanded: Set<String> = []

    private static let shown = 6

    var body: some View {
        if !markets.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Competing players").mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    if fromCache { Text("Last seen online").mbText(.caption, color: MB.inkFaint) }
                }
                if !loaded {
                    MBSkeletonCard(kind: .strip)
                    MBSkeletonCard(kind: .strip)
                } else if lists.values.allSatisfy({ (l: [PlayerCompetitor]) -> Bool in l.isEmpty }) {
                    let retry: Bool = fromCache || !online.isSignedIn
                    MBEmptyState(drawing: .nothingYet, title: emptyTitle, actionTitle: retry ? "Try again" : nil,
                                 action: retry ? { Task { await load() } } : nil)
                } else {
                    ForEach(markets) { (m: CompetitorMarket) in market(m) }
                }
            }
            .task(id: markets) { await load() }
        }
    }

    private var emptyTitle: String {
        if !online.isSignedIn { return "Sign in to see the other players in your markets." }
        if fromCache { return "Other players' companies show when you are online." }
        return "No other player runs a company in your markets yet."
    }

    @ViewBuilder private func market(_ m: CompetitorMarket) -> some View {
        let list: [PlayerCompetitor] = lists[m.id] ?? []
        if !list.isEmpty {
            let open: Bool = expanded.contains(m.id)
            let visible: [PlayerCompetitor] = open ? list : Array(list.prefix(Self.shown))
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(m.trade + " \u{00B7} " + m.city).mbText(.caption, color: MB.inkFaint)
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { (pair: (offset: Int, element: PlayerCompetitor)) in
                        if pair.offset > 0 {
                            Rectangle().fill(MB.hair).frame(height: 1).padding(.leading, MBRowMetrics.separatorInset)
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
        if let o = c.owner {
            NavigationLink { PlayerProfileView(playerID: o.id, knownName: o.displayName) } label: { rowBody(c) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("competitor-\(c.id)")
        } else {
            rowBody(c)
        }
    }

    private func rowBody(_ c: PlayerCompetitor) -> some View {
        let who: String = c.owner?.displayName ?? "Owner keeps to themselves"
        let place: String = c.sameCity ? "" : " \u{00B7} " + c.city
        let size: String = Self.sizeWord(c.staff)
        return MBRow(title: c.name, subtitle: who + place + " \u{00B7} " + c.health.title, chevron: c.owner != nil, leading: {
            PlayerAvatar(colour: c.owner?.avatarColour ?? 0, size: 36, seed: c.owner?.displayName ?? c.name, look: c.owner?.avatarLook)
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                MBPill(text: Self.priceWord(c.priceLevel), direction: .flat)
                if !size.isEmpty { Text(size).mbText(.caption, color: MB.inkSoft) }
            }
        })
    }

    static func priceWord(_ level: Int) -> String { level < 0 ? "Cheaper" : (level > 0 ? "Dearer" : "Market price") }

    static func sizeWord(_ staff: Int) -> String {
        if staff <= 0 { return "" }
        let size: String = staff < 5 ? "Small" : (staff < 20 ? "Mid-sized" : "Large")
        return size + " \u{00B7} " + (staff == 1 ? "1 staff" : "\(staff) staff")
    }

    private func load() async {
        let service = online.service
        let found: [(String, [PlayerCompetitor]?)] = await withTaskGroup(of: (String, [PlayerCompetitor]?).self) { group in
            for m in markets {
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
