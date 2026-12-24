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
    @Published var sending: [LiveOrder] = []
    @Published private(set) var pulsing: Set<String> = []
    private var prints: [String: Int] = [:]
    let service: any ExchangeLiveService = OnlineBackend.exchangeLive

    var live: Bool { service.isLive }

    func refresh() async {
        guard service.isLive else { loaded = true; return }
        do {
            let fresh: [LiveListing] = try await service.board()
            me = try await service.me()
            board = fresh
            record(fresh)
            pulse(fresh)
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

    private func pulse(_ listings: [LiveListing]) {
        var next: [String: Int] = [:]
        for l in listings {
            var h = Hasher()
            h.combine(l.price)
            h.combine(l.volume)
            next[l.id] = h.finalize()
        }
        let first: Bool = prints.isEmpty
        let ids: [String] = LiveDiff.changed(old: prints, new: next, limit: 3)
        prints = next
        guard !first, !ids.isEmpty else { return }
        pulsing = Set(ids)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            pulsing = []
        }
    }
}

@MainActor enum ExchangeLive {
    private static var formatters: [String: DateFormatter] = [:]

    static func currency(_ code: String, _ e: GameEngine) -> Currency {
        guard let c = e.data.countries.countries.first(where: { (x: Country) -> Bool in x.currencyCode == code }) else { return e.homeCurrency }
        return Currency(country: c, rates: e.context.rates(e.state))
    }

    static func price(_ v: Double, _ cur: Currency) -> String { MBMoneyFormat.price(v * cur.rate, cur).text }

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
        let pct: String = NumberStyle.home.number(abs(listing.change * 100), decimals: 1)
        return listing.name + ", " + price + ", " + (listing.change >= 0 ? "up " : "down ") + pct + "%"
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
                            Text(listing.ownerName).mbText(.micro, color: MB.inkSoft)
                        }
                        Text(listing.name).mbText(.name, color: MB.ink)
                    }
                    Spacer(minLength: MB.Space.s)
                    MarketPriceFigure(value: listing.price * currency.rate, currency: currency, role: .rowFigure)
                    MBPill(text: MarketFormat.percent(listing.change, decimals: 2), direction: marketDirection(listing.change))
                }
                HStack(spacing: MB.Space.m) {
                    if history.count >= 2 {
                        MBSparkline(points: history, tone: marketTone(listing.change >= 0)).frame(width: 64, height: 28)
                    }
                    Text("Cap " + currency.compact(listing.marketCap * currency.rate) + " \u{00B7} Vol " + listing.volume.formatted())
                        .mbText(.caption, color: MB.inkSoft)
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
            MBScroll {
                if !model.live {
                    MBEmptyState(drawing: .cloudOff, title: "The players' exchange is offline. Sign in to trade other players' shares.")
                } else if !model.loaded {
                    MBSkeletonCard(kind: .half)
                    MBSkeletonCard(kind: .half)
                } else if model.failed && model.board.isEmpty {
                    MBEmptyState.nothingYet(title: "No players' shares are listed right now. Prices update by themselves.", action: nil)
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
            .mbLive(topics: [.exchange], screen: .marketOrExchange) { await model.refresh() }
            .mbSheet(item: $ticket, title: { _ in "Order" }, detent: .page) { (l: LiveListing) in
                MarketOrderTicket(kind: .live(listingID: l.id), live: model)
            }
            .mbSheet(item: $listCandidate, title: { (c: Company) -> String in "List " + c.name }, detent: .page) { (c: Company) in
                ExchangeListingSheet(company: c, live: model)
            }
        }
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let others: [LiveListing] = model.board.filter { (l: LiveListing) -> Bool in !l.mine }
        let mine: [LiveListing] = model.board.filter { (l: LiveListing) -> Bool in l.mine }
        statusRow
        if !model.me.orders.isEmpty || !model.sending.isEmpty { orders(e) }
        if !model.me.holdings.isEmpty { holdings(e) }
        heading("Companies of other players")
        if others.isEmpty {
            MBEmptyState.nothingYet(title: "No other company is listed yet. When another player lists a company, its shares can be bought here.")
        } else {
            LazyVStack(spacing: MB.Space.s) {
                ForEach(others) { (l: LiveListing) in listing(e, l) }
            }
        }
        heading("Your companies")
        LazyVStack(spacing: MB.Space.s) {
            ForEach(mine) { (l: LiveListing) in listing(e, l) }
        }
        listable(e, mine)
    }

    private func heading(_ text: String) -> some View {
        Text(text).mbText(.cardTitle, color: MB.ink)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func listing(_ e: GameEngine, _ l: LiveListing) -> some View {
        LiveListingCard(listing: l, currency: ExchangeLive.currency(l.currency, e), history: model.history[l.id] ?? []) { ticket = l }
            .mbLivePulse(model.pulsing.contains(l.id))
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
                Text("\(model.me.orders.count + model.sending.count)").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(model.sending) { (o: LiveOrder) in
                let l: LiveListing? = model.board.first { (x: LiveListing) -> Bool in x.id == o.listingID }
                let cur: Currency = ExchangeLive.currency(l?.currency ?? "", e)
                let buy: Bool = o.side == "buy"
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    MBStatusPill(text: buy ? "Buy" : "Sell", state: buy ? .ok : .bad)
                    Text(o.name).mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text("Sending").mbText(.caption, color: MB.inkSoft)
                    Text("\(o.remaining.formatted()) at " + ExchangeLive.price(o.price, cur)).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .mbPending(true)
                .transition(.opacity)
            }
            ForEach(model.me.orders) { (o: LiveOrder) in
                let l: LiveListing? = model.board.first { (x: LiveListing) -> Bool in x.id == o.listingID }
                let cur: Currency = ExchangeLive.currency(l?.currency ?? "", e)
                let buy: Bool = o.side == "buy"
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        MBStatusPill(text: buy ? "Buy" : "Sell", state: buy ? .ok : .bad)
                        Text(o.name).mbText(.name, color: MB.ink)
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
                .opacity(OnlineActions.shared.isPending(scope: "order:" + o.id) ? 0.4 : 1)
                .animation(MBMotion.fade, value: OnlineActions.shared.isPending(scope: "order:" + o.id))
            }
        }
    }

    private func holdings(_ e: GameEngine) -> some View {
        InvestSection("Your shares") {
            MBRowStack(inset: 0) {
                ForEach(model.me.holdings) { (h: LiveHolding) in
                    let cur: Currency = ExchangeLive.currency(h.currency, e)
                    let result: Double = h.value - h.cost
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(h.name).mbText(.name, color: MB.ink)
                            Spacer(minLength: MB.Space.s)
                            MBRollingFigure(value: h.value * cur.rate, currency: cur, role: .rowFigure)
                        }
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(h.shares.formatted()) shares \u{00B7} paid " + cur.compact(h.cost * cur.rate)).mbText(.caption, color: MB.inkSoft)
                            Spacer(minLength: MB.Space.s)
                            MBMoney(amount: result * cur.rate, currency: cur, role: .caption, kind: .change)
                        }
                    }
                    .padding(.vertical, MB.Space.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder private func listable(_ e: GameEngine, _ mine: [LiveListing]) -> some View {
        let listed: Set<String> = Set(mine.map { (l: LiveListing) -> String in l.companyKey })
        let free: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status == .open && !listed.contains("own.\(c.id)") }
        if !free.isEmpty {
            InvestSection("Not listed yet") {
                MBRowStack(inset: 0) {
                    ForEach(free) { (c: Company) in
                        MBRow(title: c.name) {
                            Button("List") {
                                MBHaptics.play(.tick)
                                listCandidate = c
                            }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        }
                    }
                }
            }
        }
    }

    private func cancel(_ o: LiveOrder) {
        let spec = WriteSpec(op: "cancel_exchange_order", args: ["order": .string(o.id)], label: "Cancel order for " + o.name,
                             scope: "order:" + o.id, overlay: .remove)
        Task {
            if case .done = await OnlineActions.shared.perform(spec) { store.show("Order cancelled.") }
            await model.refresh()
        }
    }
}
