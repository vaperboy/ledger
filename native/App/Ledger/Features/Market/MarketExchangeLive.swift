import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation
import OnlineLogic

/// Reads and orders on the player exchange. The server owns prices, hours, matching and money; this only shows what it sends.
@MainActor final class ExchangeLiveModel: ObservableObject {
    @Published var board: [LiveListing] = []
    @Published var me: LiveMe = LiveMe(holdings: [], orders: [])
    @Published var failed = false
    @Published var loaded = false
    let service: any ExchangeLiveService = OnlineBackend.exchangeLive

    var live: Bool { service.isLive }

    func refresh() async {
        guard service.isLive else { loaded = true; return }
        do {
            board = try await service.board()
            me = try await service.me()
            failed = false
        } catch {
            failed = true
        }
        loaded = true
    }
}

enum ExchangeLive {
    /// The currency a listing is quoted in; the home currency if the code is unknown.
    static func currency(_ code: String, _ e: GameEngine) -> Currency {
        guard let c = e.data.countries.countries.first(where: { (x: Country) -> Bool in x.currencyCode == code }) else { return e.homeCurrency }
        return Currency(country: c, rates: e.context.rates(e.state))
    }

    static func price(_ v: Double, _ cur: Currency) -> String { ExchangeUI.price(v * cur.rate, cur) }

    static func clock(_ d: Date, tz: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE HH:mm"
        f.timeZone = TimeZone(identifier: tz) ?? TimeZone.current
        return f.string(from: d)
    }

    static func status(_ l: LiveListing) -> String {
        if l.isOpen { return l.closesAt.map { (d: Date) -> String in "Open until " + clock(d, tz: l.tz) } ?? "Open" }
        return l.opensAt.map { (d: Date) -> String in "Closed. Opens " + clock(d, tz: l.tz) } ?? "Closed"
    }
}

struct ExchangeLivePage: View {
    @Environment(GameStore.self) var store
    @Environment(\.outsidePalette) private var P
    @StateObject private var model = ExchangeLiveModel()
    @State private var ticket: LiveListing? = nil
    @State private var listCandidate: Company? = nil

    var body: some View {
        if let e = store.engine {
            Group {
                if !model.live {
                    EmptyState(glyph: Glyph.stats, title: "The players' exchange is offline",
                               message: "Connect and sign in to buy and sell shares of other players' companies. Your own shares are under Positions.")
                } else if !model.loaded {
                    ProgressView().frame(maxWidth: .infinity).padding(Theme.Space.l)
                } else if model.failed && model.board.isEmpty {
                    EmptyState(glyph: Glyph.stats, title: "Could not reach the exchange", message: "Check your connection. This page tries again by itself.")
                } else {
                    content(e)
                }
            }
            .task { await model.refresh() }
            .mbLive(topics: [.exchange], screen: .marketOrExchange) { await model.refresh() }
            .mbSheet(item: $ticket, title: { _ in "Order" }, detent: .full) { (l: LiveListing) in
                MarketOrderTicket(kind: .live(listingID: l.id), live: model)
            }
            .mbSheet(item: $listCandidate, title: { (c: Company) -> String in "List " + c.name }, detent: .fit) { (c: Company) in
                ExchangeListingSheet(company: c, live: model)
            }
        }
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let others: [LiveListing] = model.board.filter { (l: LiveListing) -> Bool in !l.mine }
        let mine: [LiveListing] = model.board.filter { (l: LiveListing) -> Bool in l.mine }
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if !model.me.orders.isEmpty { orders(e) }
            if !model.me.holdings.isEmpty { holdings(e) }
            MarketLabel(title: "Companies of other players", note: others.isEmpty ? "" : "\(others.count)")
            if others.isEmpty {
                EmptyState(glyph: Glyph.stats, title: "No other company is listed yet", message: "When another player lists a company, its shares can be bought here.")
            } else {
                ForEach(others) { (l: LiveListing) in card(e, l) }
            }
            MarketLabel(title: "Your companies")
            ForEach(mine) { (l: LiveListing) in card(e, l) }
            listable(e, mine)
        }
    }

    private func card(_ e: GameEngine, _ l: LiveListing) -> some View {
        let cur: Currency = ExchangeLive.currency(l.currency, e)
        return Button {
            MBHaptics.play(.tick)
            ticket = l
        } label: {
            cardLabel(l, cur)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("exchange-live-\(l.id)")
    }

    /// Split from `card` so the compiler type-checks each part quickly.
    private func cardLabel(_ l: LiveListing, _ cur: Currency) -> some View {
        let bid: String = l.bestBid.map { (v: Double) -> String in ExchangeLive.price(v, cur) } ?? "none"
        let ask: String = l.bestAsk.map { (v: Double) -> String in ExchangeLive.price(v, cur) } ?? "none"
        let cap: String = "Market cap " + cur.tidyShort(l.marketCap * cur.rate)
        let day: String = "Day " + ExchangeLive.price(l.dayLow, cur) + " to " + ExchangeLive.price(l.dayHigh, cur)
        let quotes: String = "Bid " + bid + " \u{00B7} Ask " + ask
        return VStack(alignment: .leading, spacing: 0) {
            ExchangeCard {
                HStack(alignment: .top, spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        Text(l.mine ? "YOURS" : l.ownerName.uppercased()).textStyle(.label, tint: l.mine ? P.accent : P.inkFaint).lineLimit(1)
                        Text(l.name.tidyText).textStyle(.headline).lineLimit(1)
                    }
                    Spacer(minLength: Theme.Space.s)
                    VStack(alignment: .trailing, spacing: Theme.Space.xxs) {
                        Text(ExchangeLive.price(l.price, cur)).textStyle(.figure, numeric: true).lineLimit(1).minimumScaleFactor(0.7)
                        ExchangeChangeTag(change: l.change)
                    }
                }
                HStack {
                    Text(cap).textStyle(.caption, numeric: true).lineLimit(1)
                    Spacer(minLength: Theme.Space.s)
                    Text("Volume \(l.volume.formatted())").textStyle(.caption, numeric: true).lineLimit(1)
                }
                HStack {
                    Text(day).textStyle(.caption, numeric: true).lineLimit(1)
                    Spacer(minLength: Theme.Space.s)
                    if l.myShares > 0 { Text("You hold \(l.myShares.formatted())").textStyle(.caption, tint: P.accent, numeric: true, weight: .semibold) }
                }
                HStack {
                    Text(quotes).textStyle(.caption, numeric: true).lineLimit(1)
                }
                Text(ExchangeLive.status(l)).textStyle(.caption, tint: l.isOpen ? P.gain : P.caution)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func orders(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            MarketLabel(title: "Your open orders", note: "\(model.me.orders.count)")
            ForEach(model.me.orders) { (o: LiveOrder) in
                let l: LiveListing? = model.board.first { (x: LiveListing) -> Bool in x.id == o.listingID }
                let cur: Currency = ExchangeLive.currency(l?.currency ?? "", e)
                ExchangeCard {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                        Text(o.side == "buy" ? "BUY" : "SELL").textStyle(.caption, tint: o.side == "buy" ? P.gain : P.loss, weight: .bold)
                        Text(o.name.tidyText).textStyle(.headline).lineLimit(1)
                        Spacer(minLength: Theme.Space.s)
                        Text("\(o.remaining.formatted()) at " + ExchangeLive.price(o.price, cur)).textStyle(.body, numeric: true).lineLimit(1)
                    }
                    if o.queued { Text("Waits for the market to open.").textStyle(.caption, tint: P.caution) }
                    HStack {
                        Spacer()
                        Button("Cancel order") { cancel(o) }.buttonStyle(SmallOutlineButtonStyle())
                    }
                }
            }
        }
    }

    private func holdings(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            MarketLabel(title: "Your shares")
            ForEach(model.me.holdings) { (h: LiveHolding) in
                let cur: Currency = ExchangeLive.currency(h.currency, e)
                let result: Double = h.value - h.cost
                ExchangeCard {
                    HStack(alignment: .firstTextBaseline) {
                        Text(h.name.tidyText).textStyle(.headline).lineLimit(1)
                        Spacer(minLength: Theme.Space.s)
                        Text(cur.tidyShort(h.value * cur.rate)).textStyle(.headline, numeric: true)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(h.shares.formatted()) shares \u{00B7} paid " + cur.tidyShort(h.cost * cur.rate)).textStyle(.caption, numeric: true).lineLimit(1)
                        Spacer(minLength: Theme.Space.s)
                        Text(MarketFormat.money(result * cur.rate, cur)).textStyle(.caption, tint: P.change(result), numeric: true, weight: .semibold).lineLimit(1)
                    }
                }
            }
        }
    }

    @ViewBuilder private func listable(_ e: GameEngine, _ mine: [LiveListing]) -> some View {
        let listed: Set<String> = Set(mine.map { (l: LiveListing) -> String in l.companyKey })
        let free: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status == .open && !listed.contains("own.\(c.id)") }
        if !free.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ForEach(free) { (c: Company) in
                    ExchangeCard {
                        HStack {
                            Text(c.name.tidyText).textStyle(.headline).lineLimit(1)
                            Spacer(minLength: Theme.Space.s)
                            Button("List on the exchange") { MBHaptics.play(.tick); listCandidate = c }.buttonStyle(SmallOutlineButtonStyle())
                        }
                    }
                }
            }
        }
    }

    private func cancel(_ o: LiveOrder) {
        Task {
            do {
                try await model.service.cancel(orderID: o.id)
                store.show("Order cancelled.")
            } catch {
                store.show((error as? OnlineError)?.errorDescription ?? "That order is already settled.", tone: "warn")
            }
            await model.refresh()
        }
    }
}
