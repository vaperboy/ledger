import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum MarketBoardWords {
    static let weekdays: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func closeWord(day: Int) -> String { day <= 4 ? "the close on \(weekdays[day])" : "the close on Monday" }
}

struct PositionLine: Equatable, Sendable {
    var id: String
    var name: String
    var shares: Int
    var value: Double
    var cost: Double
    var result: Double
    var fraction: Double
}

struct ExchangeBoardSummary: ScreenSummary {
    var rows: [ExchangeRow]
    var histories: [String: [Double]]
    var orders: [ExchangeOpenOrder]
    var orderNames: [Int: String]
    var positions: [PositionLine]
    var realised: Double
    var held: Double
    var tradingResult: Double
    var index: ExchangeRow?
    var indexHistory: [Double]
    var day: Int
    var lastRun: Int
    var closeLines: [String]
    var listed: [ExchangeRow]
    var currency: Currency
    var saveID: String

    static func make(_ e: GameEngine) -> ExchangeBoardSummary {
        let book: ExchangeBook = ExchangeBook(e.state)
        let rows: [ExchangeRow] = e.exchangeMarket
        var histories: [String: [Double]] = [:]
        for r in rows { histories[r.id] = Array((book.instruments[r.id]?.history ?? []).suffix(30)) }
        let orders: [ExchangeOpenOrder] = e.exchangeOrders
        var names: [Int: String] = [:]
        for o in orders { names[o.id] = rows.first { (r: ExchangeRow) -> Bool in r.id == o.instrument }?.name ?? o.instrument }
        let held: [ExchangePosition] = book.positions.values.filter { (p: ExchangePosition) -> Bool in p.shares > 0 }
            .sorted { (a: ExchangePosition, b: ExchangePosition) -> Bool in a.instrument < b.instrument }
        let total: Double = max(1, held.reduce(0) { (a: Double, p: ExchangePosition) -> Double in a + Double(p.shares) * (book.instruments[p.instrument]?.close ?? 0) })
        var lines: [PositionLine] = []
        for p in held {
            guard let inst = book.instruments[p.instrument] else { continue }
            let value: Double = Double(p.shares) * inst.close
            lines.append(PositionLine(id: p.instrument, name: inst.name, shares: p.shares, value: value, cost: p.cost, result: value - p.cost, fraction: value / total))
        }
        let closing: [String] = e.state.reportLines.map { (m: Message) -> String in m.title }.filter { (t: String) -> Bool in t.hasPrefix("Closing auction:") }
        return ExchangeBoardSummary(
            rows: rows,
            histories: histories,
            orders: orders,
            orderNames: names,
            positions: lines,
            realised: book.realised,
            held: PublicExchange.holdingsValue(e.state),
            tradingResult: PublicExchange.tradingResult(e.state),
            index: rows.first { (r: ExchangeRow) -> Bool in r.id == PublicExchange.worldIndex },
            indexHistory: Array((book.instruments[PublicExchange.worldIndex]?.history ?? []).suffix(30)),
            day: e.state.day,
            lastRun: book.lastRun,
            closeLines: closing,
            listed: rows.filter { (r: ExchangeRow) -> Bool in r.kind == "own" && r.mine > 0 },
            currency: e.homeCurrency,
            saveID: GameStore.saveID(e.state)
        )
    }
}

struct MarketCloseMemory: Codable, Equatable {
    struct SeenOrder: Codable, Equatable {
        var id: Int
        var name: String
        var side: String
        var shares: Int
    }

    var lastRun: Int
    var orders: [SeenOrder]

    private static func key(_ saveID: String) -> String { "market.closeSeen." + saveID }

    static func load(_ saveID: String) -> MarketCloseMemory? {
        guard let data = UserDefaults.standard.data(forKey: key(saveID)) else { return nil }
        return try? JSONDecoder().decode(MarketCloseMemory.self, from: data)
    }

    func save(_ saveID: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: MarketCloseMemory.key(saveID))
    }

    static func remember(_ s: ExchangeBoardSummary) {
        guard let memory = load(s.saveID), memory.lastRun == s.lastRun else { return }
        MarketCloseMemory(lastRun: s.lastRun, orders: seen(s)).save(s.saveID)
    }

    static func seen(_ summary: ExchangeBoardSummary) -> [SeenOrder] {
        summary.orders.map { (o: ExchangeOpenOrder) -> SeenOrder in
            SeenOrder(id: o.id, name: summary.orderNames[o.id] ?? o.instrument, side: o.side == .buy ? "buy" : "sell", shares: o.shares)
        }
    }

    static func fills(previous: MarketCloseMemory, summary: ExchangeBoardSummary) -> [SeenOrder] {
        let open: Set<Int> = Set(summary.orders.map { (o: ExchangeOpenOrder) -> Int in o.id })
        return previous.orders.filter { (o: SeenOrder) -> Bool in
            !open.contains(o.id) && summary.closeLines.contains { (line: String) -> Bool in line.contains(o.name) }
        }
    }
}

struct BellState: Equatable {
    var settled: Int
    var fills: [MarketCloseMemory.SeenOrder]
}

func marketDirection(_ change: Double) -> MBPill.Direction {
    change > 0.00005 ? .up : (change < -0.00005 ? .down : .flat)
}

func marketTone(_ up: Bool) -> MBSparkline.Tone { up ? .gain : .loss }

struct MarketPriceFigure: View {
    var value: Double
    var currency: Currency
    var role: MBTextRole

    var body: some View {
        MBRollingFigure(value: value, currency: currency, role: role, kind: .amount, decimals: MBMoneyFormat.priceDecimals(value, currency))
    }
}

enum ExchangeMoves {
    static let shown = 4

    static func shares(_ rows: [ExchangeRow]) -> [ExchangeRow] { rows.filter { $0.kind != "com" } }

    static func materials(_ rows: [ExchangeRow]) -> [ExchangeRow] { rows.filter { $0.kind == "com" } }

    static func ranked(_ rows: [ExchangeRow]) -> [ExchangeRow] {
        rows.enumerated().sorted { (a: (offset: Int, element: ExchangeRow), b: (offset: Int, element: ExchangeRow)) -> Bool in
            let x: Double = abs(a.element.change), y: Double = abs(b.element.change)
            return x == y ? a.offset < b.offset : x > y
        }.map { (p: (offset: Int, element: ExchangeRow)) -> ExchangeRow in p.element }
    }
}

struct MarketExchangePage: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var open: (MarketRoute) -> Void
    @State private var bell: BellState? = nil
    @State private var rock: Int = 0

    var body: some View {
        if let s = store.summary("market.board", { (e: GameEngine) -> ExchangeBoardSummary in ExchangeBoardSummary.make(e) }) {
            page(s)
        }
    }

    private func page(_ s: ExchangeBoardSummary) -> some View {
        let ranked: [ExchangeRow] = ExchangeMoves.ranked(s.rows)
        return MBScroll {
            hero(s)
            if !s.positions.isEmpty { results(s) }
            if ranked.isEmpty {
                MBEmptyState.nothingYet(title: "No shares to show yet. Prices appear after the market's first close.")
            } else {
                board("Biggest moves at the last close", rows: Array(ranked.prefix(ExchangeMoves.shown)), from: 0, s)
            }
            VentureExchangeSection(open: open)
            if !(bell?.fills ?? []).isEmpty { fills }
            let rest: [ExchangeRow] = Array(ranked.dropFirst(ExchangeMoves.shown))
            let shareRows: [ExchangeRow] = ExchangeMoves.shares(rest)
            let goodRows: [ExchangeRow] = ExchangeMoves.materials(rest)
            if !shareRows.isEmpty { board("Other shares", rows: shareRows, from: ExchangeMoves.shown, s) }
            if !goodRows.isEmpty { board("Raw materials", rows: goodRows, from: ExchangeMoves.shown + shareRows.count, s) }
            if let idx = s.index, s.indexHistory.count >= 2 { indexCard(s, idx) }
            if !s.positions.isEmpty || !s.listed.isEmpty { shares(s) }
        }
        .task(id: s.lastRun) { await close(s) }
        .onChange(of: s.orders) { _, _ in MarketCloseMemory.remember(s) }
    }

    private func nextClose(_ day: Int) -> String {
        day <= 4 ? "Next close: today, \(MarketBoardWords.weekdays[day])" : "Next close: Monday"
    }

    private func hero(_ s: ExchangeBoardSummary) -> some View {
        let waiting: String = s.orders.isEmpty ? "No orders waiting." : (s.orders.count == 1 ? "1 order waiting." : "\(s.orders.count) orders waiting.")
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Exchange list").mbText(.caption, color: MB.inkSoft)
            Text("\(s.rows.count) listed").mbText(.dashFigure)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text((bell != nil ? "Closing bell" : nextClose(s.day)) + ". " + waiting).mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .animation(MBMotion.fade, value: bell != nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if bell != nil {
                MBIconView(.bell, size: MB.Icon.m, color: MB.brassHi)
                    .mbBellRing(rock)
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exchange-hero")
    }

    private func results(_ s: ExchangeBoardSummary) -> some View {
        MBFigureGrid(items: [
            MBFigureItem(label: "Held on the exchange", value: s.currency.compact(s.held)),
            MBFigureItem(label: "Trading result", value: s.currency.change(s.tradingResult, compact: true),
                         tint: abs(s.tradingResult) < 0.5 ? MB.ink : MB.change(s.tradingResult)),
            MBFigureItem(label: "Realised", value: s.currency.change(s.realised, compact: true))
        ])
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exchange-results")
    }

    private func board(_ title: String, rows: [ExchangeRow], from start: Int, _ s: ExchangeBoardSummary) -> some View {
        InvestSection(title: title, trailing: { Text("Last close and day").mbText(.micro, color: MB.inkSoft) }) {
            MBRowStack(inset: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { (pair: (offset: Int, element: ExchangeRow)) in
                    let settled: Bool = bell.map { (b: BellState) -> Bool in start + pair.offset < b.settled } ?? true
                    ExchangeShareCard(row: pair.element, currency: s.currency, history: s.histories[pair.element.id] ?? [], settled: settled) {
                        open(.stock(pair.element.id))
                    }
                }
            }
        }
    }

    private func indexCard(_ s: ExchangeBoardSummary, _ idx: ExchangeRow) -> some View {
        let up: Bool = (s.indexHistory.last ?? 0) >= (s.indexHistory.first ?? 0)
        return Button {
            MBHaptics.play(.tick)
            open(.stock(PublicExchange.worldIndex))
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("World Index").mbText(.cardTitle, color: MB.ink)
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    MarketPriceFigure(value: idx.close, currency: s.currency, role: .cardFigure)
                    MBPill(text: MarketFormat.percent(idx.change, decimals: 2), direction: marketDirection(idx.change))
                }
                MBSparkline(points: s.indexHistory, tone: marketTone(up)).frame(maxWidth: .infinity).frame(height: 56)
                Text("One closing auction a trading day. Orders wait for the close.").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("exchange-index")
    }

    private var fills: some View {
        InvestSection("Filled at the close") {
            ForEach(bell?.fills ?? [], id: \.id) { (f: MarketCloseMemory.SeenOrder) in
                fillCard(f).transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(MBMotion.enter, value: (bell?.fills ?? []).count)
    }

    private func fillCard(_ f: MarketCloseMemory.SeenOrder) -> some View {
        HStack(spacing: MB.Space.s) {
            MBStatusPill(text: f.side == "buy" ? "Buy" : "Sell", state: f.side == "buy" ? .ok : .bad)
            Text(f.name).mbText(.name, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            Text(f.shares.whole).mbText(.rowFigure, color: MB.inkBright)
            MBSeal(text: "Filled")
        }
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
    }

    private func shares(_ s: ExchangeBoardSummary) -> some View {
        InvestSection("Your shares") {
            if !s.positions.isEmpty {
                MarketAllocationBar(lines: s.positions)
                MBRowStack(inset: 0) {
                    ForEach(s.positions, id: \.id) { (line: PositionLine) in
                        ExchangePositionCard(line: line, currency: s.currency) { open(.stock(line.id)) }
                    }
                }
            }
            ForEach(s.listed) { (r: ExchangeRow) in
                MBRow(title: r.name, subtitle: "\(r.mine.whole) shares \u{00B7} worth " + s.currency.compact(r.value))
            }
        }
    }

    private func close(_ s: ExchangeBoardSummary) async {
        let current: MarketCloseMemory = MarketCloseMemory(lastRun: s.lastRun, orders: MarketCloseMemory.seen(s))
        guard let previous = MarketCloseMemory.load(s.saveID) else {
            current.save(s.saveID)
            return
        }
        guard s.lastRun > previous.lastRun, !s.rows.isEmpty else {
            MarketCloseMemory(lastRun: previous.lastRun, orders: current.orders).save(s.saveID)
            return
        }
        let fills: [MarketCloseMemory.SeenOrder] = Array(MarketCloseMemory.fills(previous: previous, summary: s).prefix(3))
        let total: Int = MarketCloseMemory.fills(previous: previous, summary: s).count
        current.save(s.saveID)
        withAnimation(MBMotion.fade) { bell = BellState(settled: 0, fills: []) }
        MBHaptics.play(.bell)
        MBSound.play(.closingBell)
        if !reduceMotion { rock += 1 }
        await MBMotion.sleep(0.45)
        let steps: Int = min(8, s.rows.count)
        for k in 1...steps {
            let settled: Int = k == steps ? s.rows.count : k
            withAnimation(MBMotion.roll) { bell?.settled = settled }
            if k < steps { await MBMotion.sleep(0.06) }
        }
        await MBMotion.sleep(0.3)
        for f in fills {
            withAnimation(MBMotion.enter) { bell?.fills.append(f) }
            await MBMotion.sleep(0.22)
        }
        await MBMotion.sleep(0.4)
        withAnimation(MBMotion.fade) { bell = nil }
        if total > 0 { store.show("Closing auction: \(total) orders filled.") }
    }
}

struct MarketOrdersPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    @ObservedObject var live: ExchangeLiveModel

    var body: some View {
        if let e = store.engine, let s = store.summary("market.board", { (g: GameEngine) -> ExchangeBoardSummary in ExchangeBoardSummary.make(g) }) {
            let waiting: Bool = !s.orders.isEmpty || !live.me.orders.isEmpty || !live.sending.isEmpty
            MBScroll {
                if !s.orders.isEmpty { atClose(s) }
                if !live.me.orders.isEmpty || !live.sending.isEmpty { LiveOrdersSection(model: live, engine: e) }
                if !waiting {
                    MBEmptyState(drawing: .emptyExchange, title: "No open orders. Leave one on a share; it settles at the day's close.")
                        .mbCard()
                        .accessibilityIdentifier("empty-exchange")
                }
            }
            .onChange(of: s.orders) { _, _ in MarketCloseMemory.remember(s) }
            .task(id: tabActive) {
                if tabActive { await live.refresh() }
            }
        }
    }

    private func atClose(_ s: ExchangeBoardSummary) -> some View {
        InvestSection(title: "Your orders", trailing: {
            Text("\(s.orders.count) of \(ExchangeRules.maxOpenOrders)").mbText(.caption, color: MB.inkSoft)
        }) {
            MBRowStack(inset: 0) {
                ForEach(Self.book(s.orders)) { (o: ExchangeOpenOrder) in
                    ExchangeOrderCard(order: o, name: s.orderNames[o.id] ?? o.instrument, cur: s.currency, day: s.day) { cancel(o) }
                        .transition(.opacity)
                }
            }
        }
        .animation(MBMotion.exit, value: s.orders.map { (o: ExchangeOpenOrder) -> Int in o.id })
    }

    private static func book(_ orders: [ExchangeOpenOrder]) -> [ExchangeOpenOrder] {
        let sells: [ExchangeOpenOrder] = orders.filter { (o: ExchangeOpenOrder) -> Bool in o.side == .sell }.sorted { (a: ExchangeOpenOrder, b: ExchangeOpenOrder) -> Bool in a.limit > b.limit }
        let buys: [ExchangeOpenOrder] = orders.filter { (o: ExchangeOpenOrder) -> Bool in o.side == .buy }.sorted { (a: ExchangeOpenOrder, b: ExchangeOpenOrder) -> Bool in a.limit > b.limit }
        return sells + buys
    }

    private func cancel(_ o: ExchangeOpenOrder) {
        let ok: Bool? = store.act { (g: inout GameEngine) -> Bool in g.cancelExchangeOrder(id: o.id) }
        if ok == true { store.show("Order cancelled.") } else { store.show("That order is already settled.", tone: "warn") }
    }
}

struct MarketAllocationBar: View {
    var lines: [PositionLine]
    @State private var width: CGFloat = 0
    @State private var grown: Bool = false
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    static let shades: [Double] = [1, 0.68, 0.46, 0.30, 0.18]

    static func color(_ index: Int, palette: MBPalette, accent: MBAccent) -> Color {
        if palette.isPhone { return accent.color.opacity(shades[index % shades.count]) }
        let game: [Color] = [MB.brassHi, MB.info, MB.gain, MB.series4, MB.series5]
        return game[index % game.count]
    }

    private var spoken: String {
        "Allocation: " + lines.map { (p: PositionLine) -> String in "\(p.name) \(Figures.percent(p.fraction, decimals: 0))" }.joined(separator: ", ")
    }

    var body: some View {
        let room: CGFloat = max(0, width - CGFloat(max(0, lines.count - 1)) * MB.Space.xxs)
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 10)
            .overlay(alignment: .leading) {
                HStack(spacing: MB.Space.xxs) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { (pair: (offset: Int, element: PositionLine)) in
                        Capsule()
                            .fill(Self.color(pair.offset, palette: palette, accent: accent))
                            .frame(width: grown ? room * CGFloat(min(max(pair.element.fraction, 0), 1)) : 0)
                            .animation(MBMotion.gauge.delay(Double(pair.offset) * MBMotion.stagger), value: grown)
                    }
                }
            }
            .clipped()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { (w: CGFloat) in
                if abs(w - width) > 0.5 { width = w }
            }
            .onAppear { grown = true }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
    }
}

struct ExchangeShareCard: View {
    var row: ExchangeRow
    var currency: Currency
    var history: [Double]
    var settled: Bool = true
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    private var previousClose: Double { row.close / (1 + row.change) }
    private var shownClose: Double { settled ? row.close : previousClose }
    private var shownChange: Double { settled ? row.change : 0 }

    private var spoken: String {
        let price: String = MBMoneyFormat.parts(row.close, currency: currency, signed: false, short: false).spoken
        let pct: String = NumberStyle.home.number(abs(row.change * 100), decimals: 1)
        var s: String = row.name + ", " + price + ", " + (row.change >= 0 ? "up " : "down ") + pct + "%"
        if row.mine > 0 { s += ", you hold \(row.mine)" }
        return s
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.s) {
                if !type.isAccessibilitySize { MarketCodeText(code: MarketCode.of(row.name)) }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    HStack(spacing: MB.Space.xs) {
                        Text(row.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        if row.kind == "own" { MBStatusPill(text: "Yours", state: .live) }
                    }
                    status
                }
                Spacer(minLength: MB.Space.xs)
                if history.count >= 2, !type.isAccessibilitySize {
                    MBSparkline(points: history, tone: marketTone(row.change >= 0), tinted: true).frame(width: 52, height: 24)
                }
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    MarketPriceFigure(value: shownClose, currency: currency, role: .rowFigure)
                    MBPill(text: MarketFormat.percent(shownChange, decimals: 2), direction: marketDirection(shownChange))
                        .animation(MBMotion.fade, value: settled)
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(settled ? 1 : 0.55)
            .animation(MBMotion.fade, value: settled)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("exchange-share-\(row.id)")
    }

    @ViewBuilder private var status: some View {
        if row.halted {
            MBStatusPill(text: "Trading stopped", state: .bad)
        } else if let b = row.blocked {
            MBStatusPill(text: b, state: .tight)
        } else if row.mine > 0 {
            Text("You hold \(row.mine.whole)").mbText(.caption, color: MB.brass)
        } else if row.openOrders > 0 {
            Text(row.openOrders == 1 ? "1 open order" : "\(row.openOrders) open orders").mbText(.caption, color: MB.inkSoft)
        }
    }
}

struct ExchangeOrderCard: View {
    var order: ExchangeOpenOrder
    var name: String
    var cur: Currency
    var day: Int
    var cancel: () -> Void

    private var meaning: String {
        let when: String = MarketBoardWords.closeWord(day: day)
        return order.side == .buy ? "Fills at \(when) if the price is at or below your limit." : "Fills at \(when) if the price is at or above your limit."
    }

    var body: some View {
        let buy: Bool = order.side == .buy
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .center, spacing: MB.Space.s) {
                Capsule().fill(MBInk(buy ? MB.gain : MB.loss)).frame(width: 3, height: 34)
                MBStatusPill(text: buy ? "Buy" : "Sell", state: buy ? .ok : .bad)
                Text(name).mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(order.shares.whole) at " + MBMoneyFormat.price(order.limit, cur).text).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
            }
            HStack(alignment: .top, spacing: MB.Space.s) {
                Text(meaning).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Cancel") {
                    MBHaptics.play(.tick)
                    cancel()
                }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("exchange-cancel-\(order.id)")
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ExchangePositionCard: View {
    var line: PositionLine
    var currency: Currency
    var action: () -> Void

    var body: some View {
        let share: Double? = line.cost > 0.5 ? line.result / line.cost : nil
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(line.name).mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: line.value, currency: currency, role: .rowFigure)
                }
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text("\(line.shares.whole) shares \u{00B7} paid " + currency.compact(line.cost)).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: line.result, currency: currency, role: .caption, kind: .change)
                    if let share { Text("(" + MarketFormat.percent(share) + ")").mbText(.caption, color: MB.change(line.result)) }
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("exchange-position-\(line.id)")
    }
}
