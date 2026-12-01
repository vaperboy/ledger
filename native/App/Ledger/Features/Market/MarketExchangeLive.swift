import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation
import OnlineLogic

@MainActor final class ExchangeLiveModel: ObservableObject {
    @Published var board: [LiveListing] = []
    @Published var me: LiveMe = LiveMe(holdings: [], orders: [])
    @Published var failed = false
    @Published var loaded = false
    @Published private(set) var lastGood: Date?
    @Published private(set) var history: [String: [Double]] = [:]
    let service: any ExchangeLiveService = OnlineBackend.exchangeLive

    var live: Bool { service.isLive }

    func refresh() async {
        guard service.isLive else { loaded = true; return }
        do {
            let fresh: [LiveListing] = try await service.board()
            me = try await service.me()
            board = fresh
            record(fresh)
            failed = false
            lastGood = Date()
        } catch {
            failed = true
        }
        loaded = true
    }

    private func record(_ listings: [LiveListing]) {
        for l in listings {
            var points: [Double] = history[l.id] ?? []
            if points.last != l.price {
                points.append(l.price)
                history[l.id] = Array(points.suffix(20))
            }
        }
    }

    func reportOwnValues(_ values: [String: Double]) async {
        guard service.isLive else { return }
        for l in board where l.mine {
            guard let v = values[l.companyKey], v > 0 else { continue }
            let current: Double = l.navPerShare * Double(l.totalShares)
            let target: Double = min(current * 1.1, max(current * 0.9, v))
            if current > 0, abs(target / current - 1) >= 0.01 { try? await service.reportValue(listingID: l.id, value: target.rounded()) }
        }
    }
}

struct LiveOwnValuesSummary: ScreenSummary {
    var values: [String: Double]

    static func make(_ e: GameEngine) -> LiveOwnValuesSummary {
        var out: [String: Double] = [:]
        for co in e.state.companies where co.status == .open {
            let cur: Currency = e.currency(for: co)
            out["own.\(co.id)"] = Valuation.companyValue(co, state: e.state, trades: e.data.catalog) / max(cur.rate, 0.000001)
        }
        return LiveOwnValuesSummary(values: out)
    }
}

@MainActor enum ExchangeLive {
    private static var formatters: [String: DateFormatter] = [:]

    static func currency(_ code: String, _ e: GameEngine) -> Currency {
        guard let c = e.data.countries.countries.first(where: { (x: Country) -> Bool in x.currencyCode == code }) else { return e.homeCurrency }
        return Currency(country: c, rates: e.context.rates(e.state))
    }

    static func price(_ v: Double, _ cur: Currency) -> String { MBMoneyFormat.price(v * cur.rate, cur) }

    static func clock(_ d: Date, tz: String) -> String {
        let f: DateFormatter
        if let cached = formatters[tz] {
            f = cached
        } else {
            f = DateFormatter()
            f.dateFormat = "EEE HH:mm"
            f.timeZone = TimeZone(identifier: tz) ?? TimeZone.current
            formatters[tz] = f
        }
        return f.string(from: d)
    }

    static func status(_ l: LiveListing) -> String {
        if l.isOpen { return l.closesAt.map { (d: Date) -> String in "Open until " + clock(d, tz: l.tz) } ?? "Open" }
        return l.opensAt.map { (d: Date) -> String in "Closed. Opens " + clock(d, tz: l.tz) } ?? "Closed"
    }
}

struct LiveListingCard: View {
    var listing: LiveListing
    var currency: Currency
    var history: [Double]
    var action: () -> Void

    private var spoken: String {
        let price: String = MBMoneyFormat.parts(listing.price * currency.rate, currency: currency, signed: false, short: false).spoken
        let pct: String = String(format: "%.1f", abs(listing.change * 100))
        return listing.name.tidyText + ", " + price + ", " + (listing.change >= 0 ? "up " : "down ") + pct + " percent"
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        if listing.mine {
                            MBStatusPill(text: "Yours", state: .live)
                        } else {
                            Text(listing.ownerName).mbText(.micro, color: MB.inkSoft).lineLimit(1)
                        }
                        Text(listing.name.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
                    }
                    Spacer(minLength: MB.Space.s)
                    MarketPriceFigure(value: listing.price * currency.rate, currency: currency, role: .rowFigure)
                    MBPill(text: MarketFormat.percent(listing.change, decimals: 2), direction: marketDirection(listing.change))
                }
                HStack(spacing: MB.Space.m) {
                    if history.count >= 2 {
                        MBSparkline(points: history, tone: marketTone(listing.change >= 0)).frame(width: 64, height: 28)
                    }
                    Text("Cap " + currency.tidyShort(listing.marketCap * currency.rate) + " \u{00B7} Vol " + listing.volume.formatted())
                        .mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("exchange-live-\(listing.id)")
    }
}

struct ExchangeLivePage: View {
    @Environment(GameStore.self) var store
    @StateObject private var model = ExchangeLiveModel()
    @State private var ticket: LiveListing? = nil
    @State private var listCandidate: Company? = nil

    var body: some View {
        if let e = store.engine {
            let own: LiveOwnValuesSummary? = store.summary("market.live.values", { (g: GameEngine) -> LiveOwnValuesSummary in LiveOwnValuesSummary.make(g) })
            MBScroll {
                if !model.live {
                    MBEmptyState(drawing: .glyph(.cloudOff), title: "The players' exchange is offline. Sign in to trade other players' shares.")
                } else if !model.loaded {
                    MBSkeletonCard(kind: .half)
                    MBSkeletonCard(kind: .half)
                } else if model.failed && model.board.isEmpty {
                    MBEmptyState(drawing: .error, title: "Could not reach the exchange. This page tries again by itself.")
                } else {
                    content(e)
                }
            }
            .task {
                while !Task.isCancelled {
                    await model.refresh()
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                }
            }
            .task(id: own?.values ?? [:]) { await model.reportOwnValues(own?.values ?? [:]) }
            .mbLive(topics: [.exchange], screen: .marketOrExchange) { await model.refresh() }
            .sheet(item: $ticket) { (l: LiveListing) in
                ExchangeTicketSheet(listing: l, model: model).environment(store)
                    .mbLive(topics: [.exchange, .exchangeBook(l.id)], screen: .marketOrExchange) { await model.refresh() }
            }
            .sheet(item: $listCandidate) { (c: Company) in
                ExchangeListingSheet(company: c, model: model).environment(store)
            }
        }
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let others: [LiveListing] = model.board.filter { (l: LiveListing) -> Bool in !l.mine }
        let mine: [LiveListing] = model.board.filter { (l: LiveListing) -> Bool in l.mine }
        statusRow
        if !model.me.orders.isEmpty { orders(e) }
        if !model.me.holdings.isEmpty { holdings(e) }
        Text("Companies of other players").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
        if others.isEmpty {
            MBEmptyState(drawing: .nothingYet, title: "No other company is listed yet. When another player lists a company, its shares can be bought here.")
        } else {
            LazyVStack(spacing: MB.Space.s) {
                ForEach(others) { (l: LiveListing) in listing(e, l) }
            }
        }
        Text("Your companies").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
        LazyVStack(spacing: MB.Space.s) {
            ForEach(mine) { (l: LiveListing) in listing(e, l) }
        }
        listable(e, mine)
    }

    private func listing(_ e: GameEngine, _ l: LiveListing) -> some View {
        LiveListingCard(listing: l, currency: ExchangeLive.currency(l.currency, e), history: model.history[l.id] ?? []) { ticket = l }
    }

    private var statusRow: some View {
        let fresh: Bool = model.lastGood.map { (d: Date) -> Bool in Date().timeIntervalSince(d) < 30 } ?? false
        let next: LiveListing? = model.board.first { (l: LiveListing) -> Bool in (l.isOpen ? l.closesAt : l.opensAt).map { (d: Date) -> Bool in d > Date() } ?? false }
        return HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            if model.failed, let last = model.lastGood {
                MBStatusPill(text: "Not up to date", state: .tight)
                Text("Last update " + last.formatted(.relative(presentation: .named))).mbText(.caption, color: MB.inkSoft)
            } else if fresh && !model.failed {
                MBStatusPill(text: "Live", state: .live)
            }
            Spacer(minLength: MB.Space.s)
            if let next, let at = next.isOpen ? next.closesAt : next.opensAt {
                Text(next.isOpen ? "Closes in" : "Opens in").mbText(.caption, color: MB.inkSoft)
                Text(timerInterval: Date()...at, countsDown: true).mbText(.smallFigure, color: MB.inkBright)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func orders(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Your open orders").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(model.me.orders.count)").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(model.me.orders) { (o: LiveOrder) in
                let l: LiveListing? = model.board.first { (x: LiveListing) -> Bool in x.id == o.listingID }
                let cur: Currency = ExchangeLive.currency(l?.currency ?? "", e)
                let buy: Bool = o.side == "buy"
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        MBStatusPill(text: buy ? "Buy" : "Sell", state: buy ? .ok : .bad)
                        Text(o.name.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
                        Spacer(minLength: MB.Space.s)
                        Text("\(o.remaining.formatted()) at " + ExchangeLive.price(o.price, cur)).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
                    }
                    if o.queued { Text("Waits for the market to open.").mbText(.caption, color: MB.caution) }
                    HStack {
                        Spacer()
                        Button("Cancel") { cancel(o) }.buttonStyle(MBQuietButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }
        }
    }

    private func holdings(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your shares").mbText(.cardTitle, color: MB.ink)
            ForEach(model.me.holdings) { (h: LiveHolding) in
                let cur: Currency = ExchangeLive.currency(h.currency, e)
                let result: Double = h.value - h.cost
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(h.name.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
                        Spacer(minLength: MB.Space.s)
                        MBMoney(amount: h.value * cur.rate, currency: cur, role: .rowFigure)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(h.shares.formatted()) shares \u{00B7} paid " + cur.tidyShort(h.cost * cur.rate)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                        Spacer(minLength: MB.Space.s)
                        MBMoney(amount: result * cur.rate, currency: cur, role: .caption, kind: .change)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }
        }
    }

    @ViewBuilder private func listable(_ e: GameEngine, _ mine: [LiveListing]) -> some View {
        let listed: Set<String> = Set(mine.map { (l: LiveListing) -> String in l.companyKey })
        let free: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status == .open && !listed.contains("own.\(c.id)") }
        ForEach(free) { (c: Company) in
            MBRow(title: c.name.tidyText) {
                Button("List") {
                    MBHaptics.play(.tick)
                    listCandidate = c
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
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

struct ExchangeTicketSheet: View {
    var listing: LiveListing
    @ObservedObject var model: ExchangeLiveModel
    @Environment(GameStore.self) var store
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
                MBHaptics.play(.outcomeGood)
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

struct ExchangeListingSheet: View {
    var company: Company
    @ObservedObject var model: ExchangeLiveModel
    @Environment(GameStore.self) var store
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
                store.show("\(company.name.tidyText) is on the exchange.")
                await model.refresh()
                dismiss()
            } catch {
                store.show((error as? OnlineError)?.errorDescription ?? "That did not work.", tone: "warn")
            }
        }
    }
}
