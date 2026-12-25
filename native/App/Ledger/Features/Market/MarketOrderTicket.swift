import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation
import OnlineLogic

enum MarketOrderKind: Hashable, Identifiable {
    case buyAsset(assetID: String?)
    case sellPosition(positionID: String)
    case exchange(instrumentID: String)
    case live(listingID: String)
    case fundCommit(offerID: String)
    case fundSale(fundID: Int)

    var id: String {
        switch self {
        case .buyAsset(let id): return "buy." + (id ?? "none")
        case .sellPosition(let id): return "sell." + id
        case .exchange(let id): return "xch." + id
        case .live(let id): return "live." + id
        case .fundCommit(let id): return "commit." + id
        case .fundSale(let id): return "fundsale.\(id)"
        }
    }

    var title: String {
        switch self {
        case .buyAsset: return "Buy"
        case .sellPosition: return "Sell"
        case .exchange, .live: return "Order"
        case .fundCommit: return "Commit to a fund"
        case .fundSale: return "Sell a fund stake"
        }
    }
}

struct OrderPreview: Equatable {
    var name: String
    var kindLine: String
    var price: Double?
    var priceChange: Double?
    var cost: Double
    var receive: Double
    var fee: Double
    var feeLabel: String
    var cashNow: Double
    var cashAfter: Double
    var lines: [String]
    var refusal: String?
    var sliderRange: ClosedRange<Double>
    var sliderStep: Double
    var isWaitingOrder: Bool
    var marks: [MBSliderMark] = []
    var extraLines: [MBOrderTicket<EmptyView>.Line] = []
    var currencyCode: String = ""
    var statusOpen: Bool? = nil
    var holdsCost: Bool = true
}

@MainActor @Observable final class MarketOrderModel {
    enum Phase: Equatable {
        case editing, sending, filled(String), placed(String), countered(Double), declined(String), failed(String)
    }

    static let multiples: [Double] = [1, 2, 5, 10, 25]

    var kind: MarketOrderKind
    var assetID: String?
    var amount: Double = 0
    var side: ExchangeSide = .buy
    var limitText: String = ""
    var market: Bool = false
    var preview: OrderPreview?
    var phase: Phase = .editing
    var seeded: Bool = false

    private var presetSide: ExchangeSide?

    init(kind: MarketOrderKind, side preset: ExchangeSide? = nil) {
        self.kind = kind
        presetSide = preset
        if case .buyAsset(let id) = kind { assetID = id }
    }

    func recompute(_ e: GameEngine, live: ExchangeLiveModel?) {
        if !seeded { seed(e, live: live) }
        let next: OrderPreview? = build(e, live: live)
        if let next {
            let lo: Double = next.sliderRange.lowerBound
            let hi: Double = next.sliderRange.upperBound
            if !defaulted {
                defaulted = true
                amount = defaultAmount(lo, hi, next.sliderStep)
            } else if amount < lo || amount > hi {
                amount = min(max(amount, lo), hi)
            }
        }
        preview = next
    }

    private var defaulted: Bool = false

    private func defaultAmount(_ lo: Double, _ hi: Double, _ step: Double) -> Double {
        switch kind {
        case .buyAsset: return lo
        case .sellPosition: return 1
        case .exchange, .live: return min(max(lo, 1), min(10, hi))
        case .fundCommit: return 0
        case .fundSale: return 1
        }
    }

    private func seed(_ e: GameEngine, live: ExchangeLiveModel?) {
        seeded = true
        let cur: Currency = e.homeCurrency
        switch kind {
        case .exchange(let id):
            if let row = e.exchangeMarket.first(where: { (r: ExchangeRow) -> Bool in r.id == id }) {
                limitText = Self.plain(row.close, cur, .toNearestOrEven)
                if let presetSide { side = presetSide } else if row.kind == "own" { side = .sell }
            }
        case .live(let id):
            if let l = live?.board.first(where: { (x: LiveListing) -> Bool in x.id == id }) {
                limitText = NumberStyle.home.number(l.price, decimals: 2)
            }
        default: break
        }
    }

    static func plain(_ v: Double, _ cur: Currency, _ rule: FloatingPointRoundingRule) -> String {
        let local: Double = v / cur.rate
        if abs(local) >= 100 { return NumberStyle.home.number(local.rounded(rule), decimals: 0) }
        return NumberStyle.home.number((local * 100).rounded(rule) / 100, decimals: 2)
    }

    func parsedLimit(_ rate: Double) -> Double {
        let cleaned: String = limitText.replacingOccurrences(of: ",", with: ".").filter { (c: Character) -> Bool in c.isNumber || c == "." }
        return (Double(cleaned) ?? 0) * rate
    }

    private func build(_ e: GameEngine, live: ExchangeLiveModel?) -> OrderPreview? {
        let cur: Currency = e.homeCurrency
        switch kind {
        case .buyAsset: return buyAsset(e, cur)
        case .sellPosition(let id): return sellPosition(e, cur, id)
        case .exchange(let id): return exchange(e, cur, id)
        case .live(let id): return liveListing(e, live, id)
        case .fundCommit(let id): return fundCommit(e, cur, id)
        case .fundSale(let id): return fundSale(e, cur, id)
        }
    }

    private func buyAsset(_ e: GameEngine, _ cur: Currency) -> OrderPreview? {
        guard let id = assetID, let asset = MarketData.asset(e, id: id) else { return nil }
        let q: MarketUI.TradePreview = MarketData.buyPreview(e, asset, owner: .player, amount: amount)
        return OrderPreview(name: asset.name, kindLine: asset.risk, price: asset.price, priceChange: asset.weekChange, cost: q.amount + q.fee,
                            receive: 0, fee: q.fee, feeLabel: q.feeLabel, cashNow: e.state.cash, cashAfter: q.cashAfter, lines: [], refusal: q.refusal,
                            sliderRange: 0...max(q.available, 0), sliderStep: max(1, (q.available / 100).rounded()), isWaitingOrder: false,
                            currencyCode: cur.country.currencyCode)
    }

    private func sellPosition(_ e: GameEngine, _ cur: Currency, _ id: String) -> OrderPreview? {
        guard let p = MarketData.position(e, id: id) else { return nil }
        let f: Double = p.wholeOnly ? 1 : amount
        let q: MarketUI.TradePreview = MarketData.sellPreview(e, p, fraction: f)
        let range: ClosedRange<Double> = p.wholeOnly ? 1...1 : 0.25...1
        return OrderPreview(name: p.name, kindLine: p.assetClass.word, price: p.price, priceChange: p.weekChange, cost: 0, receive: q.cashChange,
                            fee: q.fee, feeLabel: q.feeLabel, cashNow: e.state.cash, cashAfter: q.cashAfter, lines: [], refusal: q.refusal,
                            sliderRange: range, sliderStep: 0.25, isWaitingOrder: false, currencyCode: cur.country.currencyCode)
    }

    private func canSell(_ row: ExchangeRow, _ e: GameEngine) -> Int {
        let book: ExchangeBook = ExchangeBook(e.state)
        if row.kind == "own", let id = Int(row.id.dropFirst(3)), let co = e.state.company(id) {
            let t: CapTable.Table = CapTable.table(co)
            return ExchangeRules.ownerSellable(owned: t.you, openSells: book.openSells(row.id), total: t.total)
        }
        return ExchangeRules.holderSellable(owned: row.mine, openSells: book.openSells(row.id))
    }

    private func exchange(_ e: GameEngine, _ cur: Currency, _ id: String) -> OrderPreview? {
        guard let row = e.exchangeMarket.first(where: { (r: ExchangeRow) -> Bool in r.id == id }) else { return nil }
        let limit: Double = parsedLimit(cur.rate)
        let shares: Int = Int(amount)
        var copy: GameEngine = e
        let result: OrderResult = copy.placeExchangeOrder(instrument: id, side: side, shares: shares, limit: limit)
        var refusal: String? = nil
        if case .refused(let why) = result { refusal = Self.refusalText(why, cur) }
        let hi: Double
        if side == .sell {
            hi = Double(canSell(row, e))
        } else {
            hi = min(100_000, (e.state.cash / max(limit * 1.01, 0.0001)).rounded(.down))
        }
        let px: Double = ExchangeRules.round4(limit)
        let gross: Double = Double(shares) * px
        let fee: Double = ExchangeRules.fee(gross, currency: cur)
        let isBuy: Bool = side == .buy
        let when: String = MarketBoardWords.closeWord(day: e.state.day)
        return OrderPreview(name: row.name, kindLine: row.kind == "own" ? "Your company" : "Settled at " + when, price: row.close, priceChange: row.change,
                            cost: isBuy ? gross + fee : 0, receive: isBuy ? 0 : max(gross - fee, 0), fee: fee, feeLabel: "Fee",
                            cashNow: e.state.cash, cashAfter: isBuy ? e.state.cash - gross - fee : e.state.cash, lines: happenings(e, row, cur, shares: shares, limit: limit),
                            refusal: refusal, sliderRange: 0...max(hi, 0), sliderStep: 1, isWaitingOrder: true, currencyCode: cur.country.currencyCode,
                            holdsCost: isBuy)
    }

    static func refusalText(_ why: OrderRefusal, _ cur: Currency) -> String {
        switch why {
        case .outsideBand(let lo, let hi): return why.words + " Today that is " + MBMoneyFormat.price(lo, cur).text + " to " + MBMoneyFormat.price(hi, cur).text + "."
        case .notEnoughCash(let n): return why.words + " It needs " + cur.compact(n) + " with the fee."
        case .tooSmall(let m): return why.words + " The smallest is " + cur.compact(m) + "."
        case .positionLimit(let m): return why.words + " The most is " + cur.compact(m) + "."
        default: return why.words
        }
    }

    private func happenings(_ e: GameEngine, _ row: ExchangeRow, _ cur: Currency, shares: Int, limit: Double) -> [String] {
        var out: [String] = []
        let when: String = MarketBoardWords.closeWord(day: e.state.day)
        let px: Double = ExchangeRules.round4(limit)
        let gross: Double = Double(shares) * px
        let fee: Double = ExchangeRules.fee(gross, currency: cur)
        if side == .buy {
            out.append("Your order waits for \(when). It fills only if the price closes at or below " + MBMoneyFormat.price(px, cur).text + ".")
            out.append("The most you pay is " + cur.compact(gross + fee) + ", fee of " + cur.compact(fee) + " included. The cash leaves your account only if it fills.")
            if px < row.dayLow { out.append("Your price is under the lowest close allowed next time (" + MBMoneyFormat.price(row.dayLow, cur).text + "), so it cannot fill at the next close.") }
        } else {
            out.append("Your order waits for \(when). It fills only if the price closes at or above " + MBMoneyFormat.price(px, cur).text + ".")
            let net: Double = gross - fee
            if row.kind == "own" {
                out.append("At least " + cur.compact(net) + " comes to you after the fee. The shares leave your stake, and you always keep a majority. The whole sale counts as a gain for tax.")
            } else if let pos = ExchangeBook(e.state).positions[row.id], pos.shares > 0 {
                let basis: Double = pos.cost * Double(shares) / Double(pos.shares)
                let gain: Double = net - basis
                out.append("At least " + cur.compact(net) + " comes to you after the fee: " + MarketFormat.money(gain, cur) + " against what they cost. Gains are taxed.")
            }
            if px > row.dayHigh { out.append("Your price is above the highest close allowed next time (" + MBMoneyFormat.price(row.dayHigh, cur).text + "), so it cannot fill at the next close.") }
        }
        return out
    }

    private func liveListing(_ e: GameEngine, _ live: ExchangeLiveModel?, _ id: String) -> OrderPreview? {
        guard let l = live?.board.first(where: { (x: LiveListing) -> Bool in x.id == id }) else { return nil }
        let rate: Double = ExchangeLive.currency(l.currency, e).rate
        let isBuy: Bool = side == .buy
        let held: Int = live?.me.holdings.first(where: { (h: LiveHolding) -> Bool in h.listingID == id })?.shares ?? 0
        let cashLocal: Double = e.state.cash / max(rate, 0.000001)
        let limit: Double = parsedLimit(1)
        let px: Double = market ? (isBuy ? (l.bestAsk ?? l.price) : (l.bestBid ?? l.price)) : limit
        let hi: Double = isBuy ? (cashLocal / max(px, 0.0001)).rounded(.down) : Double(held)
        let shares: Double = min(amount, max(hi, 0))
        let gross: Double = shares * px * rate
        var refusal: String? = nil
        if Int(amount) <= 0 {
            refusal = "Choose how many shares."
        } else if !market && (limit < l.limitLow || limit > l.limitHigh) {
            refusal = "That price is outside today's limits."
        } else if !market && limit <= 0 {
            refusal = "Enter a limit price."
        } else if isBuy && Double(Int(amount)) * px > cashLocal {
            refusal = "You do not have enough cash for that."
        } else if !isBuy && Int(amount) > held {
            refusal = "You do not hold that many shares."
        }
        return OrderPreview(name: l.name, kindLine: l.ownerName, price: l.price * rate, priceChange: l.change, cost: isBuy ? gross : 0, receive: isBuy ? 0 : gross,
                            fee: 0, feeLabel: "Fee", cashNow: e.state.cash, cashAfter: isBuy ? e.state.cash - gross : e.state.cash + gross, lines: [],
                            refusal: refusal, sliderRange: 0...max(hi, 0), sliderStep: 1, isWaitingOrder: !market || !l.isOpen, currencyCode: l.currency,
                            statusOpen: l.isOpen, holdsCost: isBuy)
    }

    private func fundCommit(_ e: GameEngine, _ cur: Currency, _ id: String) -> OrderPreview? {
        guard let o = e.privateEquityOffersOnTable.first(where: { (x: PrivateEquity.Offer) -> Bool in x.id == id }) else { return nil }
        let index: Int = min(max(Int(amount), 0), Self.multiples.count - 1)
        let check: PrivateEquity.CommitCheck = e.fundCommitCheck(offerID: o.id, amount: o.minimum * Self.multiples[index])
        var refusal: String? = nil
        if check.result == .notRichEnough {
            refusal = "Funds take a commitment only from investors worth \(NumberStyle.home.number(PrivateEquity.netWorthMultiple, decimals: 1)) times that amount. The most you can commit now is \(cur.compact(check.largestCommitment))."
        } else if check.result == .tooSmall {
            refusal = "That is below the fund's smallest commitment."
        } else if check.result != .ok {
            refusal = "This fund is no longer open."
        }
        let lines: [MBOrderTicket<EmptyView>.Line] = [
            MBOrderTicket<EmptyView>.Line(id: "paid", label: "Paid now", amount: nil, text: "Nothing"),
            MBOrderTicket<EmptyView>.Line(id: "need", label: "Net worth it needs", amount: check.requiredNetWorth, text: nil),
            MBOrderTicket<EmptyView>.Line(id: "worth", label: "Your net worth", amount: check.netWorth, text: nil)
        ]
        return OrderPreview(name: o.name, kindLine: o.trackRecord, price: nil, priceChange: nil, cost: check.amount, receive: 0, fee: 0, feeLabel: "Fee",
                            cashNow: e.state.cash, cashAfter: e.state.cash, lines: [], refusal: refusal, sliderRange: 0...Double(Self.multiples.count - 1),
                            sliderStep: 1, isWaitingOrder: false, extraLines: lines, currencyCode: cur.country.currencyCode, holdsCost: false)
    }

    private func fundSale(_ e: GameEngine, _ cur: Currency, _ id: Int) -> OrderPreview? {
        guard let f = e.privateEquityFunds.first(where: { (x: PrivateEquity.Fund) -> Bool in x.id == id && x.live }) else { return nil }
        let q: VentureSale.Quote = e.fundSecondaryQuote(fundID: f.id)
        let ask: Double = (q.proceeds * amount).rounded()
        let lines: [MBOrderTicket<EmptyView>.Line] = [
            MBOrderTicket<EmptyView>.Line(id: "fair", label: "Value of your stake", amount: q.fairValue, text: nil),
            MBOrderTicket<EmptyView>.Line(id: "quote", label: "Buyer pays at the quote", amount: q.proceeds, text: nil)
        ]
        return OrderPreview(name: f.name, kindLine: "Fund stake", price: nil, priceChange: nil, cost: 0, receive: ask, fee: 0, feeLabel: "Fee",
                            cashNow: e.state.cash, cashAfter: e.state.cash + ask, lines: [], refusal: q.ok ? nil : q.reason,
                            sliderRange: VentureSale.askLowest...VentureSale.askHighest, sliderStep: 0.05, isWaitingOrder: false,
                            marks: [MBSliderMark(value: 1, label: "Quote")], extraLines: lines, currencyCode: cur.country.currencyCode, holdsCost: false)
    }
}

struct OrderBookLadder: View {
    var book: LiveBook?
    var loading: Bool
    var currency: Currency
    var pick: (Double) -> Void
    @State private var width: CGFloat = 0

    var body: some View {
        if loading {
            MBSkeletonCard(kind: .strip)
        } else if let book {
            let peak: Double = Double(max(1, (book.bids.prefix(5) + book.asks.prefix(5)).map { (l: LiveBook.Level) -> Int in l.shares }.max() ?? 1))
            HStack(alignment: .top, spacing: MB.Space.s) {
                column(Array(book.bids.prefix(5)), peak: peak, tint: MB.gain, who: "Buyer", leading: false)
                column(Array(book.asks.prefix(5)), peak: peak, tint: MB.loss, who: "Seller", leading: true)
            }
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in width = w }
        }
    }

    private func column(_ levels: [LiveBook.Level], peak: Double, tint: Color, who: String, leading: Bool) -> some View {
        let half: CGFloat = max(0, (width - MB.Space.s) / 2)
        return VStack(spacing: MB.Space.xs) {
            if levels.isEmpty { Text("None").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, minHeight: 24) }
            ForEach(Array(levels.enumerated()), id: \.offset) { (_: Int, l: LiveBook.Level) in
                Button {
                    MBHaptics.play(.tick)
                    pick(l.price)
                } label: {
                    Text("\(l.shares.formatted()) at " + ExchangeLive.price(l.price, currency))
                        .mbText(.smallFigure, color: MB.ink)
                        .frame(maxWidth: .infinity, minHeight: 24, alignment: leading ? .leading : .trailing)
                        .padding(.horizontal, MB.Space.s)
                        .background(alignment: leading ? .leading : .trailing) {
                            Rectangle().fill(tint.opacity(0.35)).frame(width: half * CGFloat(Double(l.shares) / peak))
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(who): \(Figures.counted(l.shares, "share", "shares")) at " + MBMoneyFormat.parts(l.price * currency.rate, currency: currency, signed: false, short: false).spoken)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct MarketOrderTicket: View {
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @Environment(\.dismiss) private var systemDismiss
    private func close() { if let done = popupClose { done() } else { systemDismiss() } }
    @State private var model: MarketOrderModel
    @State private var book: LiveBook?
    @State private var bookLoading: Bool = false
    @State private var bookFailure: String?
    @State private var amountText: String = ""
    var kind: MarketOrderKind
    var live: ExchangeLiveModel?

    init(kind: MarketOrderKind, live: ExchangeLiveModel? = nil, side: ExchangeSide? = nil) {
        self.kind = kind
        self.live = live
        _model = State(initialValue: MarketOrderModel(kind: kind, side: side))
    }

    private var inputsKey: String {
        var key: String = "\(kind.id)|\(model.assetID ?? "")|\(model.amount)|\(model.side.rawValue)|\(model.limitText)|\(model.market)|\(store.engine?.state.cash ?? 0)"
        if case .live(let id) = kind, let l = live?.board.first(where: { (x: LiveListing) -> Bool in x.id == id }) { key += "|\(l.price)|\(l.isOpen)" }
        return key
    }

    var body: some View {
        Group {
            if store.engine == nil {
                EmptyView()
            } else if case .buyAsset = kind, model.assetID == nil {
                assetList
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: -12)), removal: .opacity.combined(with: .offset(x: -12))))
            } else {
                ticket
                    .transition(.opacity.combined(with: .offset(x: 12)))
            }
        }
        .animation(MBMotion.enter, value: model.assetID)
        .mbSheetTitle(kind.title)
        .task(id: inputsKey) {
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard !Task.isCancelled, let e = store.engine else { return }
            model.recompute(e, live: live)
        }
        .task {
            guard case .live(let id) = kind, let live else { return }
            bookLoading = true
            await loadBook(live, id)
            bookLoading = false
        }
        .mbLive(topics: liveTopics, screen: .marketOrExchange) {
            guard case .live(let id) = kind, let live else { return }
            await loadBook(live, id)
        }
        .onChange(of: model.phase) { _, new in settle(new) }
    }

    private func loadBook(_ live: ExchangeLiveModel, _ id: String) async {
        do {
            book = try await live.service.book(id)
            bookFailure = nil
        } catch {
            if book == nil { bookFailure = OnlineWords.friendly(error) }
        }
    }

    private var cur: Currency? { store.engine?.homeCurrency }

    private var liveTopics: Set<LiveTopic> {
        guard case .live(let id) = kind else { return [] }
        return [.exchangeBook(id)]
    }

    private var assetList: some View {
        let assets: [MarketUI.Asset] = store.engine.map { (e: GameEngine) -> [MarketUI.Asset] in MarketData.assets(e) } ?? []
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("What to buy").mbText(.cardTitle, color: MB.ink)
            MBRowStack {
                ForEach(assets) { (a: MarketUI.Asset) in
                    Button {
                    MBHaptics.play(.select)
                    model.assetID = a.id
                } label: {
                    MBRow(title: a.name, subtitle: a.risk, leading: {
                        MBIconWell(icon: icon(a.kind))
                    }, trailing: {
                        HStack(spacing: MB.Space.s) {
                            MBSparkline(points: a.history, tone: (a.weekChange ?? 0) >= 0 ? .gain : .loss).frame(width: 52, height: 22)
                            if let c = cur { MarketPriceFigure(value: a.price, currency: c, role: .rowFigure) }
                        }
                    })
                }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("trade-asset-\(a.id)")
                }
            }
        }
    }

    private func icon(_ k: MarketAssetKind) -> MBIcon {
        switch k {
        case .crypto: return .diamond
        case .managedFund: return .person
        default: return .chartUp
        }
    }

    private var phaseBinding: Binding<MBOrderTicket<AnyView>.Phase> {
        Binding<MBOrderTicket<AnyView>.Phase>(
            get: {
                switch model.phase {
                case .sending: return .working
                case .filled(let t), .placed(let t): return .filled(t)
                default: return .idle
                }
            },
            set: { (p: MBOrderTicket<AnyView>.Phase) in
                switch p {
                case .working: model.phase = .sending
                case .idle: if model.phase == .sending { model.phase = .editing }
                default: break
                }
            })
    }

    private var amountBinding: Binding<Double> {
        Binding<Double>(get: { model.amount }, set: { (v: Double) in model.amount = v })
    }

    private var seal: String? {
        guard let p = model.preview, !p.isWaitingOrder else { return nil }
        switch kind {
        case .fundCommit: return "Signed"
        case .fundSale: return "Sold"
        default: return "Filled"
        }
    }

    private var isBuy: Bool {
        switch kind {
        case .buyAsset, .fundCommit: return true
        case .sellPosition, .fundSale: return false
        case .exchange, .live: return model.side == .buy
        }
    }

    private var holdTitles: (String, String) {
        switch kind {
        case .buyAsset: return ("Buy", "Filled")
        case .sellPosition: return ("Sell", "Filled")
        case .exchange: return ("Place", "Placed")
        case .live: return model.market ? ("Trade", "Filled") : ("Place", "Placed")
        case .fundCommit: return ("Commit", "Signed")
        case .fundSale: return ("Ask", "Sent")
        }
    }

    @ViewBuilder private var ticket: some View {
        if let p = model.preview {
            let titles: (String, String) = holdTitles
            VStack(alignment: .leading, spacing: MB.Space.m) {
                thing(p)
                MBOrderTicket<AnyView>(subject: p.name, caption: p.kindLine, amount: amountBinding, range: p.sliderRange, step: p.sliderStep, marks: p.marks.map { (m: MBSliderMark) -> (Double, String) in (m.value, m.label) },
                                       currencyCode: p.currencyCode, lines: ticketLines(p), holdTitle: titles.0, doneTitle: titles.1,
                                       tone: isBuy ? .gold : .danger, phase: phaseBinding, onHold: { await send(p) },
                                       figureFormat: figureFormat(p), figureKind: isBuy ? .cost : .amount, sealText: seal, blockedReason: p.refusal,
                                       extra: { AnyView(controls(p)) })
                reply(p)
            }
        } else {
            MBSkeletonCard(kind: .hero)
        }
    }

    private func thing(_ p: OrderPreview) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                if let px = p.price, let c = priceCurrency(p) {
                    MarketPriceFigure(value: px, currency: c, role: .cardFigure)
                }
                if let ch = p.priceChange {
                    MBPill(text: MarketFormat.percent(ch, decimals: 2), direction: ch > 0 ? .up : (ch < 0 ? .down : .flat))
                }
                if let open = p.statusOpen { MBStatusPill(text: open ? "Open" : "Closed", state: open ? .live : .closed) }
            }
            if case .live(let id) = kind, let l = live?.board.first(where: { (x: LiveListing) -> Bool in x.id == id }), !l.mine {
                AuthorSafetyButton(author: .player(l.ownerID, l.ownerName, about: l.name))
            }
            if case .live = kind, let c = priceCurrency(p) {
                if let bookFailure, book == nil, case .live(let id) = kind, let live { MBEmptyState.error(title: bookFailure, retry: { Task { await loadBook(live, id) } }) }
                OrderBookLadder(book: book, loading: bookLoading, currency: c) { (v: Double) in
                    model.limitText = NumberStyle.home.number(v, decimals: 2)
                    model.market = false
                }
            }
        }
    }

    private func priceCurrency(_ p: OrderPreview) -> Currency? {
        guard let e = store.engine else { return nil }
        if case .live(let id) = kind, let l = live?.board.first(where: { (x: LiveListing) -> Bool in x.id == id }) { return ExchangeLive.currency(l.currency, e) }
        return e.homeCurrency
    }

    private func figureFormat(_ p: OrderPreview) -> ((Double) -> String)? {
        guard let c = cur else { return nil }
        switch kind {
        case .buyAsset: return nil
        case .sellPosition: return { (v: Double) -> String in "\(Figures.percent(v, decimals: 0))" }
        case .exchange, .live: return { (v: Double) -> String in "\(Int(v).formatted()) shares" }
        case .fundCommit(let id):
            let minimum: Double = store.engine?.privateEquityOffersOnTable.first(where: { (x: PrivateEquity.Offer) -> Bool in x.id == id })?.minimum ?? 0
            return { (v: Double) -> String in
                let i: Int = min(max(Int(v), 0), MarketOrderModel.multiples.count - 1)
                return c.compact(minimum * MarketOrderModel.multiples[i])
            }
        case .fundSale: return { (v: Double) -> String in NumberStyle.home.number(v, decimals: 2) + "\u{00D7}" }
        }
    }

    private func ticketLines(_ p: OrderPreview) -> [MBOrderTicket<AnyView>.Line] {
        var out: [MBOrderTicket<AnyView>.Line] = []
        switch kind {
        case .fundCommit:
            out.append(MBOrderTicket<AnyView>.Line(id: "commit", label: "Your commitment", amount: p.cost, text: nil))
        case .fundSale:
            out.append(MBOrderTicket<AnyView>.Line(id: "ask", label: "You ask", amount: p.receive, text: nil))
        default:
            if isBuy {
                out.append(MBOrderTicket<AnyView>.Line(id: "cost", label: "It costs", amount: p.cost, text: nil))
            } else {
                out.append(MBOrderTicket<AnyView>.Line(id: "receive", label: "You receive", amount: p.receive, text: nil))
            }
            if p.fee > 0 {
                out.append(MBOrderTicket<AnyView>.Line(id: "fee", label: p.feeLabel, amount: p.fee, text: nil))
            } else {
                out.append(MBOrderTicket<AnyView>.Line(id: "fee", label: p.feeLabel, amount: nil, text: "None"))
            }
            out.append(MBOrderTicket<AnyView>.Line(id: "after", label: "Cash after", amount: p.cashAfter, text: nil))
        }
        for l in p.extraLines { out.append(MBOrderTicket<AnyView>.Line(id: l.id, label: l.label, amount: l.amount, text: l.text)) }
        return out
    }

    @ViewBuilder private func controls(_ p: OrderPreview) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            switch kind {
            case .exchange, .live:
                MBSegmented(selection: $model.side, items: [ExchangeSide.buy, ExchangeSide.sell], title: { (s: ExchangeSide) -> String in s == .buy ? "Buy" : "Sell" }, style: .tabs,
                            label: "Side", identifier: { (s: ExchangeSide) -> String in "ticket-side-\(s.rawValue)" })
                if case .live = kind {
                    MBSegmented(selection: $model.market, items: [false, true], title: { (m: Bool) -> String in m ? "Market" : "Limit" }, style: .range,
                                label: "Order type", identifier: { (m: Bool) -> String in "exchange-kind-\(m)" })
                }
                if !(model.market && isLive) { limitControls }
                if case .exchange = kind { exchangeLines(p) }
            case .buyAsset:
                amountField(p)
            case .fundCommit:
                MBTermCapsules(total: 10, done: 0)
                Text("The fund calls money in steps, charges fees and pays back as it sells. Most return comes late. You can sell your share later at a discount.")
                    .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            case .fundSale:
                Text("Secondary buyers pay under the fund's value. You give up everything it still pays out, and the gain is taxed.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            default: EmptyView()
            }
        }
    }

    @ViewBuilder private func amountField(_ p: OrderPreview) -> some View {
        if let c = cur {
            MBField(text: $amountText, placeholder: "0", prefix: c.country.currencySymbol, isAmount: true)
                .accessibilityIdentifier("ticket-amount")
                .onChange(of: amountText) { _, new in typed(new, c, p.sliderRange) }
                .onChange(of: model.amount) { _, new in synced(new, c) }
        }
    }

    private func amountDigits(_ internalAmount: Double, _ c: Currency) -> String {
        let local: Double = (internalAmount / c.rate).rounded()
        return local > 0 ? String(Int(saturating: local)) : ""
    }

    private func typed(_ text: String, _ c: Currency, _ range: ClosedRange<Double>) {
        let cleaned: String = text.replacingOccurrences(of: ",", with: ".").filter { (ch: Character) -> Bool in ch.isNumber || ch == "." }
        let wanted: Double = (Double(cleaned) ?? 0) * c.rate
        let clamped: Double = min(max(wanted, range.lowerBound), range.upperBound)
        if abs(model.amount - clamped) > 0.0001 { model.amount = clamped }
        if clamped < wanted - 0.5 { amountText = amountDigits(clamped, c) }
    }

    private func synced(_ amount: Double, _ c: Currency) {
        let cleaned: String = amountText.replacingOccurrences(of: ",", with: ".").filter { (ch: Character) -> Bool in ch.isNumber || ch == "." }
        let shown: Double = ((Double(cleaned) ?? 0) * c.rate)
        if abs(shown - amount) > c.rate { amountText = amountDigits(amount, c) }
    }

    private var isLive: Bool {
        if case .live = kind { return true }
        return false
    }

    @ViewBuilder private var limitControls: some View {
        if let c = cur {
            MBField(text: $model.limitText, prefix: c.country.currencySymbol, isAmount: true)
            if case .exchange(let id) = kind, let row = store.engine?.exchangeMarket.first(where: { (r: ExchangeRow) -> Bool in r.id == id }) {
                HStack(spacing: MB.Space.s) {
                    MBChip(title: "Band low", isSelected: false) { model.limitText = MarketOrderModel.plain(row.low, c, .up) }
                    MBChip(title: "Last close", isSelected: false) { model.limitText = MarketOrderModel.plain(row.close, c, .toNearestOrEven) }
                    MBChip(title: "Band high", isSelected: false) { model.limitText = MarketOrderModel.plain(row.high, c, .down) }
                }
            }
        }
    }

    @ViewBuilder private func exchangeLines(_ p: OrderPreview) -> some View {
        if let why = p.refusal {
            HStack(alignment: .top, spacing: MB.Space.s) {
                MBIconView(.warning, size: MB.Icon.s, color: MB.caution)
                Text(why).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("ticket-refusal")
        } else {
            ForEach(Array(p.lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                HStack(alignment: .top, spacing: MB.Space.s) {
                    Circle().fill(MBInk(MB.gain)).frame(width: 6, height: 6).padding(.top, MB.Space.s)
                    Text(line).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private func reply(_ p: OrderPreview) -> some View {
        switch model.phase {
        case .countered(let c):
            if let cu = cur {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("The buyer offers \(cu.compact(c)) instead, the most they will pay this week.")
                        .mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    MBConfirmButton(title: "Sell for \(cu.compact(c))", doneTitle: "Sold", tone: .danger, identifier: "counter-go") { acceptCounter(c) }.direct()
                }
                .mbCard(lift: .flat)
                .transition(.opacity.combined(with: .offset(y: 12)))
                .onAppear {
                    MBHaptics.play(.cardLand)
                    MBSound.play(.toast)
                }
            }
        case .declined(let why):
            HStack(alignment: .top, spacing: MB.Space.s) {
                Circle().fill(MBInk(MB.loss)).frame(width: 6, height: 6).padding(.top, MB.Space.s)
                Text(why).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            .mbCard(lift: .flat)
            .transition(.opacity.combined(with: .offset(y: 12)))
            .onAppear {
                MBHaptics.play(.dealLost)
                MBSound.play(.dealLost)
            }
        default: EmptyView()
        }
    }

    private func settle(_ phase: MarketOrderModel.Phase) {
        switch phase {
        case .filled(let text):
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 900_000_000)
                close()
                store.tell("", text, tone: "good")
            }
        case .placed(let text):
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 300_000_000)
                close()
                store.tell("", text, tone: "n")
            }
        case .failed(let why):
            store.show(why, tone: "warn")
            model.phase = .editing
        default: break
        }
    }

    private func acceptCounter(_ c: Double) {
        guard case .fundSale(let id) = kind, let q = store.engine?.fundSecondaryQuote(fundID: id), let cu = cur else { return }
        let m: Double = c / max(1, q.proceeds)
        let out: VentureSale.Outcome? = store.act { (e: inout GameEngine) -> VentureSale.Outcome? in e.sellFundStake(fundID: id, askingMultiplier: m) } ?? nil
        switch out {
        case .sold(let v)?: model.phase = .filled("Sold for \(cu.compact(v)).")
        case .declined(let why)?, .unavailable(let why)?: model.phase = .declined(why)
        case .counter(let n)?: model.phase = .countered(n)
        case nil: model.phase = .failed("That fund could not be sold.")
        }
    }

    private func send(_ p: OrderPreview) async -> MBOrderTicket<AnyView>.Phase {
        model.phase = .sending
        let outcome: MarketOrderModel.Phase = await perform(p)
        model.phase = outcome
        switch outcome {
        case .filled(let t), .placed(let t): return .filled(t)
        default: return .idle
        }
    }

    private func perform(_ p: OrderPreview) async -> MarketOrderModel.Phase {
        guard let e = store.engine else { return .failed("No game is open.") }
        let cu: Currency = e.homeCurrency
        switch kind {
        case .buyAsset:
            guard let id = model.assetID, let asset = MarketData.asset(e, id: id) else { return .failed("This asset is no longer on offer.") }
            switch MarketData.buy(store, asset, owner: .player, amount: model.amount) {
            case .done(let t): return .filled(t)
            case .refused(let why): return .failed(why)
            }
        case .sellPosition(let id):
            guard let pos = MarketData.position(e, id: id) else { return .failed("This holding is gone.") }
            switch MarketData.sell(store, pos, fraction: model.amount) {
            case .done(let t): return .filled(t)
            case .refused(let why): return .failed(why)
            }
        case .exchange(let id):
            let side: ExchangeSide = model.side
            let shares: Int = Int(model.amount)
            let limit: Double = model.parsedLimit(cu.rate)
            let r: OrderResult? = store.act { (g: inout GameEngine) -> OrderResult in g.placeExchangeOrder(instrument: id, side: side, shares: shares, limit: limit) }
            switch r {
            case .placed?: return .placed("Order placed. It is settled at " + MarketBoardWords.closeWord(day: e.state.day) + ".")
            case .refused(let why)?: return .failed(why.words)
            case nil: return .failed("No game is open.")
            }
        case .live(let id):
            return await placeLive(e, id)
        case .fundCommit(let id):
            guard let o = e.privateEquityOffersOnTable.first(where: { (x: PrivateEquity.Offer) -> Bool in x.id == id }) else { return .failed("That fund is no longer open.") }
            let index: Int = min(max(Int(model.amount), 0), MarketOrderModel.multiples.count - 1)
            let amount: Double = o.minimum * MarketOrderModel.multiples[index]
            switch store.act({ (g: inout GameEngine) -> PrivateEquity.CommitResult in g.commitToFund(offerID: id, amount: amount) }) {
            case .ok?: return .filled("You committed \(cu.compact(amount)) to \(o.name).")
            case .tooSmall?: return .failed("That is below the fund's smallest commitment.")
            case .notRichEnough?: return .failed("Your net worth is too small for that commitment.")
            default: return .failed("That fund is no longer open.")
            }
        case .fundSale(let id):
            let m: Double = model.amount
            let out: VentureSale.Outcome? = store.act { (g: inout GameEngine) -> VentureSale.Outcome? in g.sellFundStake(fundID: id, askingMultiplier: m) } ?? nil
            switch out {
            case .sold(let v)?: return .filled("Sold for \(cu.compact(v)).")
            case .counter(let c)?: return .countered(c)
            case .declined(let why)?, .unavailable(let why)?: return .declined(why)
            case nil: return .failed("That fund could not be sold.")
            }
        }
    }

    private func placeLive(_ e: GameEngine, _ id: String) async -> MarketOrderModel.Phase {
        guard let live, let l = live.board.first(where: { (x: LiveListing) -> Bool in x.id == id }) else { return .failed("This listing is gone.") }
        let rate: Double = ExchangeLive.currency(l.currency, e).rate
        let cash: Double = e.state.cash / max(rate, 0.000001)
        let n: Int = Int(model.amount)
        let px: Double? = model.market ? nil : model.parsedLimit(1)
        let buy: Bool = model.side == .buy
        let market: Bool = model.market
        var args: [String: JSONScalar] = ["listing": .string(id), "side": .string(buy ? "buy" : "sell"), "shares": .number(Double(n)),
                                          "currency": .string(l.currency), "cash": .number(cash)]
        if let px { args["price"] = .number(px) }
        let spec = WriteSpec(op: "place_live_order", args: args, label: (buy ? "Buy " : "Sell ") + "\(n) " + l.name,
                             scope: "order:" + id, overlay: .insert)
        let draft = LiveOrder(id: "sending-" + id, listingID: id, name: l.name, side: buy ? "buy" : "sell", shares: n, remaining: n,
                              price: px ?? l.price, queued: false, createdAt: Date())
        let result: WriteResult = await OnlineActions.shared.perform(spec, apply: {
            withAnimation(MBMotion.enter) { live.sending.append(draft) }
        }, undo: {
            withAnimation(MBMotion.fade) { live.sending.removeAll { (o: LiveOrder) -> Bool in o.id == draft.id } }
        })
        await live.refresh()
        withAnimation(MBMotion.fade) { live.sending.removeAll { (o: LiveOrder) -> Bool in o.id == draft.id } }
        switch result {
        case .rolledBack:
            return .editing
        case .pending:
            return .placed("Order sent. It shows in your orders once the exchange answers.")
        case .done(let answer):
            let filled: Int = Self.count(answer.raw, "filled")
            let remaining: Int = Self.count(answer.raw, "remaining")
            if Self.flag(answer.raw, "queued") { return .placed("Order placed. It is matched when the market opens.") }
            if filled > 0 {
                if remaining > 0 { return .placed("\(filled.formatted()) of \((filled + remaining).formatted()) shares filled. The rest waits in the book.") }
                return .filled("\(filled.formatted()) shares " + (buy ? "bought." : "sold."))
            }
            return .placed(market ? "Nothing was on offer at a price you can trade at." : "Order placed. It waits in the book.")
        }
    }

    private static func count(_ raw: JSONValue, _ key: String) -> Int {
        guard case .object(let o) = raw, case .number(let n)? = o[key] else { return 0 }
        return Int(n)
    }

    private static func flag(_ raw: JSONValue, _ key: String) -> Bool {
        guard case .object(let o) = raw, case .bool(let b)? = o[key] else { return false }
        return b
    }
}

struct ExchangeListingSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    var company: Company
    var live: ExchangeLiveModel
    @State private var busy: Bool = false

    private var currency: Currency? { store.engine?.currency(for: company) }

    private var value: Double {
        guard let e = store.engine, let cur = currency else { return 0 }
        return (Valuation.companyValue(company, state: e.state, trades: e.data.catalog) / max(cur.rate, 0.000001)).rounded()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("All shares are created and you keep them. Other players can buy what you sell, but you keep at least 51%, cannot sell for \(RealTimeWords.days(4)) after listing, and a listing fee goes to the state. The price is set by the trades, never by you.")
                .mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let cur = currency {
                MBMoney(amount: value * cur.rate, currency: cur, role: .bigFigure, kind: .amount)
            }
            MBConfirmButton(title: "List", doneTitle: "Listed", tone: .gold, identifier: "exchange-list-confirm") { list() }.direct()
                .disabled(busy)
        }
    }

    private func list() {
        guard let cur = currency, !busy else { return }
        let amount: Double = value
        let code: String = cur.country.currencyCode
        let co: Company = company
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                try await live.service.list(companyKey: "own.\(co.id)", name: co.name, value: amount, currency: code)
                store.events.post(MBEvent(id: "listed.\(co.id)", level: .moment, family: .dealSigned, title: "Listed", text: "\(co.name) is on the players' exchange.", amount: amount, currencyCode: code, companyID: co.id, face: nil, crest: nil, layout: .listing, seal: "Listed", painting: "moment.listed", feel: .bell, sound: .closingBell, link: nil, choices: [], messageID: nil))
                await live.refresh()
                popupClose?()
            } catch {
                store.show(OnlineWords.friendly(error), tone: "warn")
            }
        }
    }
}
