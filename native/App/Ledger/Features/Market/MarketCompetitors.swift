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
    @Environment(\.outsidePalette) private var P
    @State private var lists: [String: [PlayerCompetitor]] = [:]
    @State private var loaded = false
    @State private var fromCache = false
    @State private var expanded: Set<String> = []

    private static let shown = 6

    var body: some View {
        if !markets.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                MarketLabel(title: "Competing players", note: fromCache ? "Last seen online" : "")
                if !loaded {
                    OnlineListState(phase: .loading) { Task { await load() } }
                } else if lists.values.allSatisfy({ (l: [PlayerCompetitor]) -> Bool in l.isEmpty }) {
                    EmptyState(glyph: Glyph.market, title: emptyTitle, actionTitle: fromCache || !online.isSignedIn ? "Try again" : nil,
                               action: fromCache || !online.isSignedIn ? { Task { await load() } } : nil, centered: false)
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
            VStack(alignment: .leading, spacing: 0) {
                Text(m.trade + " \u{00B7} " + m.city).textStyle(.caption, tint: P.inkFaint).padding(.bottom, Theme.Space.xs)
                ForEach(Array((open ? list : Array(list.prefix(Self.shown))).enumerated()), id: \.element.id) { (pair: (offset: Int, element: PlayerCompetitor)) in
                    if pair.offset > 0 { Hairline() }
                    row(pair.element)
                }
                if list.count > Self.shown {
                    Button(open ? "Show fewer" : "Show all \(list.count)") {
                        MBHaptics.play(.tick)
                        Motion.animate(Motion.quickAnimation) { if open { expanded.remove(m.id) } else { expanded.insert(m.id) } }
                    }
                    .buttonStyle(TertiaryButtonStyle(size: .compact))
                    .padding(.top, Theme.Space.xs)
                }
            }
        }
    }

    @ViewBuilder private func row(_ c: PlayerCompetitor) -> some View {
        if let o = c.owner {
            NavigationLink { PlayerProfileView(playerID: o.id, knownName: o.displayName) } label: { rowBody(c) }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("competitor-\(c.id)")
        } else {
            rowBody(c)
        }
    }

    private func rowBody(_ c: PlayerCompetitor) -> some View {
        let who: String = c.owner?.displayName ?? "Owner keeps to themselves"
        let place: String = c.sameCity ? "" : " \u{00B7} " + c.city
        let leading: LedgerRow.Leading = c.owner.map { (o: PlayerCompetitor.Owner) -> LedgerRow.Leading in .look(name: o.displayName, colour: o.avatarColour, look: o.avatarLook) }
            ?? .initials(String(c.name.prefix(1)).uppercased())
        return LedgerRow(leading: leading, title: c.name,
                         subtitle: who + place + " \u{00B7} " + c.health.title,
                         value: Self.priceWord(c.priceLevel), valueNote: Self.sizeWord(c.staff),
                         chevron: c.owner != nil, lineLimit: 1)
    }

    static func priceWord(_ level: Int) -> String { level < 0 ? "Cheaper" : (level > 0 ? "Dearer" : "Market price") }

    static func sizeWord(_ staff: Int) -> String {
        if staff <= 0 { return "" }
        let size: String = staff < 5 ? "Small" : (staff < 20 ? "Mid-sized" : "Large")
        return size + " \u{00B7} " + (staff == 1 ? "1 staff" : "\(staff) staff")
    }

    private func load() async {
        var next: [String: [PlayerCompetitor]] = [:]
        var cached = false
        for m in markets {
            do {
                let list: [PlayerCompetitor] = try await online.service.marketCompetitors(trade: m.trade, city: m.city, countryCode: m.countryCode)
                CompetitorCache.save(list, trade: m.trade, city: m.city, countryCode: m.countryCode)
                next[m.id] = list
            } catch {
                cached = true
                next[m.id] = CompetitorCache.load(trade: m.trade, city: m.city, countryCode: m.countryCode) ?? []
            }
        }
        lists = next
        fromCache = cached
        loaded = true
    }
}
