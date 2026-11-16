import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

/// Reads and orders on the player exchange. The server owns prices, hours, matching and money; this only shows what it sends.
@MainActor final class ExchangeLiveModel: ObservableObject {
    @Published var board: [LiveListing] = []
    @Published var me: LiveMe = LiveMe(holdings: [], orders: [])
    @Published var failed = false
    @Published var loaded = false
    let service: any ExchangeLiveService = OnlineBackend.exchangeLive

    var live: Bool { service.isLive }

    /// `values` holds the player's own companies' values by company key, in each company's currency; listed ones are reported within the server's step.
    func refresh(values: [String: Double] = [:]) async {
        guard service.isLive else { loaded = true; return }
        do {
            board = try await service.board()
            me = try await service.me()
            failed = false
        } catch {
            failed = true
        }
        loaded = true
        for l in board where l.mine {
            guard let v = values[l.companyKey], v > 0 else { continue }
            let current: Double = l.navPerShare * Double(l.totalShares)
            let target: Double = min(current * 1.1, max(current * 0.9, v))
            if current > 0, abs(target / current - 1) >= 0.01 { try? await service.reportValue(listingID: l.id, value: target.rounded()) }
        }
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
    @EnvironmentObject var store: GameStore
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
            .task {
                while !Task.isCancelled {
                    await model.refresh(values: ownValues(e))
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                }
            }
            .sheet(item: $ticket) { (l: LiveListing) in
                ExchangeTicketSheet(listing: l, model: model).environmentObject(store)
            }
            .sheet(item: $listCandidate) { (c: Company) in
                ExchangeListSheet(company: c, model: model).environmentObject(store)
            }
        }
    }

    private func ownValues(_ e: GameEngine) -> [String: Double] {
        var out: [String: Double] = [:]
        for co in e.state.companies where co.status == .open {
            let cur: Currency = e.currency(for: co)
            out["own.\(co.id)"] = Valuation.companyValue(co, state: e.state, trades: e.data.catalog) / max(cur.rate, 0.000001)
        }
        return out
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
            Haptics.tap()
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
                            Button("List on the exchange") { Haptics.tap(); listCandidate = c }.buttonStyle(SmallOutlineButtonStyle())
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
                Haptics.success()
                store.show("Order cancelled.")
            } catch {
                store.show((error as? OnlineError)?.errorDescription ?? "That order is already settled.", tone: "warn")
            }
            await model.refresh()
        }
    }
}

struct ExchangeTicketSheet: View {
    var listing: LiveListing
    @ObservedObject var model: ExchangeLiveModel
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.outsidePalette) private var P
    @State private var buy = true
    @State private var market = false
    @State private var sharesText = ""
    @State private var priceText = ""
    @State private var book: LiveBook? = nil
    @State private var busy = false

    private var shares: Int { Int(sharesText.filter { $0.isNumber }) ?? 0 }
    private var limit: Double? { Double(priceText.replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        let cur: Currency? = store.engine.map { (e: GameEngine) -> Currency in ExchangeLive.currency(listing.currency, e) }
        ScrollView {
            form(cur)
                .padding(Theme.Space.page)
        }
        .task { book = try? await model.service.book(listing.id) }
    }

    private var sendBlocked: Bool {
        if busy || shares <= 0 { return true }
        if market { return !listing.isOpen }
        return (limit ?? 0) <= 0
    }

    /// The order form, split from `body` so the compiler type-checks it quickly.
    @ViewBuilder private func form(_ cur: Currency?) -> some View {
        let rate: Double = cur?.rate ?? 1
        let title: String = busy ? "Sending" : (buy ? "Buy" : "Sell")
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(listing.name.tidyText).textStyle(.title)
                Text(ExchangeLive.status(listing)).textStyle(.caption, tint: listing.isOpen ? P.gain : P.caution)
                if let cur {
                    Text(lastLine(cur))
                        .textStyle(.caption).fixedSize(horizontal: false, vertical: true)
                    if let b = book { depth(b, cur) }
                }
                SegmentedPill(items: [true, false], title: { (v: Bool) -> String in v ? "Buy" : "Sell" }, selection: $buy, identifier: { (v: Bool) -> String in "exchange-side-\(v)" })
                SegmentedPill(items: [false, true], title: { (v: Bool) -> String in v ? "Market" : "Limit" }, selection: $market, identifier: { (v: Bool) -> String in "exchange-kind-\(v)" })
                field("Shares", text: $sharesText, keyboard: .numberPad)
                if !market { field("Limit price in " + listing.currency, text: $priceText, keyboard: .decimalPad) }
                Text(note).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
                Button(title) { send(rate) }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .disabled(sendBlocked)
                    .accessibilityIdentifier("exchange-send")
                if listing.mine {
                    Button("Take the company off the exchange") { delist() }.buttonStyle(SecondaryButtonStyle(size: .compact))
                }
            }
    }

    private func lastLine(_ cur: Currency) -> String {
        let last: String = ExchangeLive.price(listing.price, cur)
        let low: String = ExchangeLive.price(listing.limitLow, cur)
        let high: String = ExchangeLive.price(listing.limitHigh, cur)
        return "Last price \(last). Today's limits \(low) to \(high)."
    }

    private var note: String {
        if market { return listing.isOpen ? "A market order is filled at once at the best prices on offer. What cannot be filled is cancelled." : "The market is closed. Use a limit order and it waits until the market opens." }
        return listing.isOpen ? "A limit order fills at your price or better and the rest waits in the book until you cancel it."
                              : "The market is closed. The order waits and is matched when the market opens."
    }

    private func field(_ title: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            Text(title).textStyle(.label, tint: P.inkFaint)
            TextField(title, text: text).keyboardType(keyboard).textFieldStyle(.roundedBorder)
        }
    }

    private func depth(_ b: LiveBook, _ cur: Currency) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Buyers").textStyle(.label, tint: P.gain)
                ForEach(Array(b.bids.prefix(5).enumerated()), id: \.offset) { (_: Int, x: LiveBook.Level) in
                    Text("\(x.shares.formatted()) at " + ExchangeLive.price(x.price, cur)).textStyle(.caption, numeric: true)
                }
                if b.bids.isEmpty { Text("None").textStyle(.caption) }
            }
            Spacer(minLength: Theme.Space.s)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sellers").textStyle(.label, tint: P.loss)
                ForEach(Array(b.asks.prefix(5).enumerated()), id: \.offset) { (_: Int, x: LiveBook.Level) in
                    Text("\(x.shares.formatted()) at " + ExchangeLive.price(x.price, cur)).textStyle(.caption, numeric: true)
                }
                if b.asks.isEmpty { Text("None").textStyle(.caption) }
            }
        }
    }

    private func send(_ rate: Double) {
        guard let e = store.engine, !busy else { return }
        let cash: Double = e.state.cash / max(rate, 0.000001)
        let n: Int = shares
        let px: Double? = market ? nil : limit
        let side: Bool = buy
        busy = true
        Task {
            defer { busy = false }
            do {
                let r = try await model.service.place(listingID: listing.id, buy: side, shares: n, price: px, currency: listing.currency, cash: cash)
                Haptics.success()
                if r.queued {
                    store.show("Order placed. It is matched when the market opens.")
                } else if r.filled > 0 {
                    store.show("\(r.filled.formatted()) shares " + (side ? "bought." : "sold.") + (r.remaining > 0 ? " The rest waits in the book." : ""))
                } else {
                    store.show(market ? "Nothing was on offer at a price you can trade at." : "Order placed. It waits in the book.")
                }
                await model.refresh()
                dismiss()
            } catch {
                store.show((error as? OnlineError)?.errorDescription ?? "That order did not go through.", tone: "warn")
            }
        }
    }

    private func delist() {
        Task {
            do {
                try await model.service.delist(listingID: listing.id)
                store.show("The company is off the exchange.")
                await model.refresh()
                dismiss()
            } catch {
                store.show((error as? OnlineError)?.errorDescription ?? "That did not work.", tone: "warn")
            }
        }
    }
}

struct ExchangeListSheet: View {
    var company: Company
    @ObservedObject var model: ExchangeLiveModel
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.outsidePalette) private var P
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text("List \(company.name.tidyText)").textStyle(.title)
            Text("All shares are created and you keep them. Other players can buy what you sell, but you keep at least 51%, cannot sell in the first 28 days, and a listing fee goes to the state. The price is set by the trades, never by you.")
                .textStyle(.body).fixedSize(horizontal: false, vertical: true)
            Button(busy ? "Listing" : "List the company") { list() }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true)).disabled(busy).accessibilityIdentifier("exchange-list-confirm")
        }
        .padding(Theme.Space.page)
    }

    private func list() {
        guard let e = store.engine, !busy else { return }
        let cur: Currency = e.currency(for: company)
        let value: Double = (Valuation.companyValue(company, state: e.state, trades: e.data.catalog) / max(cur.rate, 0.000001)).rounded()
        let code: String = cur.country.currencyCode
        busy = true
        Task {
            defer { busy = false }
            do {
                try await model.service.list(companyKey: "own.\(company.id)", name: company.name, value: value, currency: code)
                Haptics.success()
                store.show("\(company.name.tidyText) is on the exchange.")
                await model.refresh()
                dismiss()
            } catch {
                store.show((error as? OnlineError)?.errorDescription ?? "That did not work.", tone: "warn")
            }
        }
    }
}
