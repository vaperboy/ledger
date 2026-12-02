import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum MarketBoardWords {
    static let weekdays: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func closeWord(day: Int) -> String { day <= 4 ? "the close on \(weekdays[day])" : "the close on Monday" }

    static func daysWord(_ n: Int) -> String { n <= 0 ? "today" : (n == 1 ? "tomorrow" : "in \(n) days") }

    static func kindWord(_ kind: String) -> String {
        switch kind {
        case "srv": return "Index"
        case "com": return "Raw material"
        case "own": return "Yours"
        default: return "Player"
        }
    }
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
        let events: [JSONValue] = e.state.rest["rep"]?["ev"].array ?? []
        let closing: [String] = events.map { (v: JSONValue) -> String in v["t"].string }.filter { (t: String) -> Bool in t.hasPrefix("Closing auction:") }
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
        MBScroll {
            hero(s)
            if let idx = s.index, s.indexHistory.count >= 2 { indexCard(s, idx) }
            if !s.orders.isEmpty || !(bell?.fills ?? []).isEmpty {
                ordersSection(s)
            } else {
                MBEmptyState(drawing: .emptyExchange, title: "No open orders. Leave one on a share; it settles at the day's close.")
                    .mbCard()
                    .accessibilityIdentifier("empty-exchange")
            }
            board(s)
            if !s.positions.isEmpty || !s.listed.isEmpty { shares(s) }
        }
        .task(id: s.lastRun) { await close(s) }
        .onChange(of: s.orders) { _, _ in remember(s) }
    }

    private func nextClose(_ day: Int) -> String {
        day <= 4 ? "Next close: today, \(MarketBoardWords.weekdays[day])" : "Next close: Monday"
    }

    private func hero(_ s: ExchangeBoardSummary) -> some View {
        let delta: Double? = abs(s.tradingResult) < 0.5 ? nil : s.tradingResult
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBHeroFigure(label: "Held on the exchange", amount: s.held, currency: s.currency, unit: "", delta: delta, deltaCaption: "trading result")
            Text(bell != nil ? "Closing bell" : nextClose(s.day)).mbText(.caption, color: MB.inkSoft)
                .contentTransition(.opacity)
                .animation(MBMotion.fade, value: bell != nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if bell != nil {
                MBIconView(.bell, size: MB.Icon.m, color: MB.brassHi)
                    .keyframeAnimator(initialValue: 0.0, trigger: rock) { content, angle in
                        content.rotationEffect(.degrees(angle))
                    } keyframes: { _ in
                        LinearKeyframe(0.0, duration: 0.001)
                        LinearKeyframe(12.0, duration: 0.1125 * TestHooks.shared.slow)
                        LinearKeyframe(-12.0, duration: 0.1125 * TestHooks.shared.slow)
                        LinearKeyframe(8.0, duration: 0.1125 * TestHooks.shared.slow)
                        LinearKeyframe(0.0, duration: 0.1125 * TestHooks.shared.slow)
                    }
                    .transition(.opacity)
            }
        }
        .accessibilityIdentifier("exchange-hero")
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

    private func ordersSection(_ s: ExchangeBoardSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your orders").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(s.orders.count) of \(ExchangeRules.maxOpenOrders)").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(bell?.fills ?? [], id: \.id) { (f: MarketCloseMemory.SeenOrder) in
                fillCard(f).transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
            if !s.orders.isEmpty {
                VStack(spacing: 0) {
                    HStack(spacing: MB.Space.s) {
                        Text("Side").mbText(.micro, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Text("Shares at limit").mbText(.micro, color: MB.inkSoft)
                    }
                    .padding(.vertical, MB.Space.s)
                    ForEach(Self.book(s.orders)) { (o: ExchangeOpenOrder) in
                        Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
                        ExchangeOrderCard(order: o, name: s.orderNames[o.id] ?? o.instrument, cur: s.currency, day: s.day) { cancel(o) }
                            .transition(.opacity)
                    }
                }
                .mbCard(lift: .flat)
            }
        }
        .animation(MBMotion.exit, value: s.orders.map { (o: ExchangeOpenOrder) -> Int in o.id })
        .animation(MBMotion.enter, value: (bell?.fills ?? []).count)
    }

    private static func book(_ orders: [ExchangeOpenOrder]) -> [ExchangeOpenOrder] {
        let sells: [ExchangeOpenOrder] = orders.filter { (o: ExchangeOpenOrder) -> Bool in o.side == .sell }.sorted { (a: ExchangeOpenOrder, b: ExchangeOpenOrder) -> Bool in a.limit > b.limit }
        let buys: [ExchangeOpenOrder] = orders.filter { (o: ExchangeOpenOrder) -> Bool in o.side == .buy }.sorted { (a: ExchangeOpenOrder, b: ExchangeOpenOrder) -> Bool in a.limit > b.limit }
        return sells + buys
    }

    private func fillCard(_ f: MarketCloseMemory.SeenOrder) -> some View {
        HStack(spacing: MB.Space.s) {
            MBStatusPill(text: f.side == "buy" ? "Buy" : "Sell", state: f.side == "buy" ? .ok : .bad)
            Text(f.name.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
            Spacer(minLength: MB.Space.s)
            Text(f.shares.formatted()).mbText(.rowFigure, color: MB.inkBright)
            MBSeal(text: "Filled")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func board(_ s: ExchangeBoardSummary) -> some View {
        Group {
            if s.rows.isEmpty {
                MBEmptyState.nothingYet(title: "No shares to show yet. Prices appear after the market's first close.")
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: MB.Space.s) {
                        Text("Share").mbText(.micro, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Text("Last close and day").mbText(.micro, color: MB.inkSoft)
                    }
                    .padding(.vertical, MB.Space.s)
                    LazyVStack(spacing: 0) {
                        ForEach(Array(s.rows.enumerated()), id: \.element.id) { (pair: (offset: Int, element: ExchangeRow)) in
                            let settled: Bool = bell.map { (b: BellState) -> Bool in pair.offset < b.settled } ?? true
                            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
                            ExchangeShareCard(row: pair.element, currency: s.currency, history: s.histories[pair.element.id] ?? [], settled: settled) {
                                open(.stock(pair.element.id))
                            }
                        }
                    }
                }
                .mbCard(lift: .flat)
            }
        }
    }

    private func shares(_ s: ExchangeBoardSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !s.positions.isEmpty {
                Text("Your shares").mbText(.cardTitle, color: MB.ink)
                MarketAllocationBar(lines: s.positions)
                Text("Realised " + MarketFormat.money(s.realised, s.currency)).mbText(.caption, color: MB.inkSoft)
                VStack(spacing: 0) {
                    ForEach(Array(s.positions.enumerated()), id: \.element.id) { (pair: (offset: Int, element: PositionLine)) in
                        if pair.offset > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                        ExchangePositionCard(line: pair.element, currency: s.currency) { open(.stock(pair.element.id)) }
                    }
                }
                .mbCard(lift: .flat)
            }
            ForEach(s.listed) { (r: ExchangeRow) in
                Button {
                    MBHaptics.play(.tick)
                    store.openCompany(Int(r.id.dropFirst(3)) ?? 0, section: .overview)
                } label: {
                    MBRow(title: r.name.tidyText, subtitle: "\(r.mine.formatted()) shares \u{00B7} worth " + s.currency.tidyShort(r.value), chevron: true)
                }
                .buttonStyle(MBPressStyle())
            }
        }
    }

    private func cancel(_ o: ExchangeOpenOrder) {
        let ok: Bool? = store.act { (g: inout GameEngine) -> Bool in g.cancelExchangeOrder(id: o.id) }
        if ok == true { store.show("Order cancelled.") } else { store.show("That order is already settled.", tone: "warn") }
    }

    private func remember(_ s: ExchangeBoardSummary) {
        guard let memory = MarketCloseMemory.load(s.saveID), memory.lastRun == s.lastRun else { return }
        MarketCloseMemory(lastRun: s.lastRun, orders: MarketCloseMemory.seen(s)).save(s.saveID)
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

struct MarketAllocationBar: View {
    var lines: [PositionLine]
    @State private var width: CGFloat = 0
    @State private var grown: Bool = false

    private var colors: [Color] { [MB.brassHi, MB.info, MB.gain, MB.series4, MB.series5] }

    private var spoken: String {
        "Allocation: " + lines.map { (p: PositionLine) -> String in "\(p.name) \(Int((p.fraction * 100).rounded())) percent" }.joined(separator: ", ")
    }

    var body: some View {
        let room: CGFloat = max(0, width - CGFloat(max(0, lines.count - 1)) * 2)
        HStack(spacing: MB.Space.xxs) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { (pair: (offset: Int, element: PositionLine)) in
                Capsule()
                    .fill(colors[pair.offset % colors.count])
                    .frame(width: grown ? room * CGFloat(pair.element.fraction) : 0)
                    .animation(MBMotion.gauge.delay(Double(pair.offset) * MBMotion.stagger), value: grown)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 10)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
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

    private var previousClose: Double { row.close / (1 + row.change) }
    private var shownClose: Double { settled ? row.close : previousClose }
    private var shownChange: Double { settled ? row.change : 0 }

    private var spoken: String {
        let price: String = MBMoneyFormat.parts(row.close, currency: currency, signed: false, short: false).spoken
        let pct: String = String(format: "%.1f", abs(row.change * 100))
        var s: String = row.name.tidyText + ", " + price + ", " + (row.change >= 0 ? "up " : "down ") + pct + " percent"
        if row.mine > 0 { s += ", you hold \(row.mine)" }
        return s
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.s) {
                Capsule()
                    .fill(shownChange > 0.00005 ? MB.gain : (shownChange < -0.00005 ? MB.loss : MB.inkFaint))
                    .frame(width: 3, height: 34)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    HStack(spacing: MB.Space.xs) {
                        Text(row.name.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
                        if row.kind == "own" { MBStatusPill(text: "Yours", state: .live) }
                    }
                    status
                }
                Spacer(minLength: MB.Space.xs)
                if history.count >= 2 {
                    MBSparkline(points: history, tone: marketTone(row.change >= 0)).frame(width: 52, height: 24)
                }
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    MarketPriceFigure(value: shownClose, currency: currency, role: .rowFigure)
                    MBPill(text: MarketFormat.percent(shownChange, decimals: 2), direction: marketDirection(shownChange))
                        .animation(MBMotion.fade, value: settled)
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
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
            MBStatusPill(text: b.tidyText, state: .tight)
        } else if row.mine > 0 {
            Text("You hold \(row.mine.formatted())").mbText(.caption, color: MB.brass)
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
                Capsule().fill(buy ? MB.gain : MB.loss).frame(width: 3, height: 34)
                MBStatusPill(text: buy ? "Buy" : "Sell", state: buy ? .ok : .bad)
                Text(name.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
                Spacer(minLength: MB.Space.s)
                Text("\(order.shares.formatted()) at " + MBMoneyFormat.price(order.limit, cur).text).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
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
                    Text(line.name.tidyText).mbText(.name, color: MB.ink).lineLimit(1)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: line.value, currency: currency, role: .rowFigure)
                }
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text("\(line.shares.formatted()) shares \u{00B7} paid " + currency.tidyShort(line.cost)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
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
