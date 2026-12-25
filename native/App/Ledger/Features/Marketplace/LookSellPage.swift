import SwiftUI
import Countries
import Simulation

struct LookPriceCard: View {
    let read: LookPriceRead?
    var yours: Int?

    var body: some View {
        if let read, !read.estimated {
            MarketStrip(read: MarketStripRead(price: Double(read.price), phrase: "for this look", source: LookMarketWords.source(read), low: Double(read.floor), high: Double(read.ceiling),
                                              bandLow: read.low.map(Double.init), bandHigh: read.high.map(Double.init), yours: yours.map(Double.init), yoursLabel: "Your price",
                                              change: LookMarketWords.trend(read.trend)),
                        money: { (v: Double) -> String in StoreText.gold(Int(v.rounded())) })
        } else if let read {
            Text(LookMarketWords.usual(read)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbWell()
                .accessibilityIdentifier("look-price-usual")
        } else {
            Text("Looking up the market price").mbText(.caption, color: MB.inkSoft)
        }
    }
}

struct LookSellPage: View {
    enum Way: String, CaseIterable, Hashable { case price = "Fixed price", auction = "Auction" }

    let look: String
    let done: () -> Void
    @Environment(GameStore.self) private var store
    private let model = LookMarketModel.shared
    @State private var amount: Double = 0
    @State private var seeded = false
    @State private var way: Way = .price
    @State private var hours = 6
    @State private var pending: PendingAction?

    init(look: String, done: @escaping () -> Void) {
        self.look = look
        self.done = done
    }

    var body: some View {
        let own: LookOwned? = model.owned(look)
        let read: LookPriceRead? = model.prices[look]
        let block: String? = own.flatMap { (o: LookOwned) -> String? in LookMarketWords.block(o) } ?? (own == nil && model.read != nil ? "You do not have this look." : nil)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            LookHero(look: look)
                .overlay(alignment: .topLeading) { MBPhotoTag(text: LookMarketWords.rarity(look).title).padding(MB.Space.m) }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(LookMarketWords.title(look)).marketSerif(24).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let own { Text(LookMarketWords.ownedLine(own)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            if model.unavailable {
                Text("Looks cannot be traded right now. Try again later.").mbText(.body, color: MB.caution).accessibilityIdentifier("look-unavailable")
            } else if let block {
                Text(block).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("look-block")
            } else {
                LookPriceCard(read: read, yours: read == nil ? nil : Int(amount))
                if let read { editor(read) }
            }
            if let why = model.problem { Text(why).mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("look-problem") }
        }
        .task {
            model.clearProblem()
            await model.refresh()
            await model.loadPrice(look)
            seed()
        }
        .onChange(of: model.prices[look]) { _, _ in seed() }
        .mbConfirm($pending)
        .accessibilityIdentifier("look-sell-page")
    }

    private func seed() {
        guard let read = model.prices[look] else { return }
        if !seeded {
            amount = Double(read.price)
            seeded = true
        }
        amount = min(max(amount, Double(read.floor)), Double(read.ceiling))
    }

    @ViewBuilder private func editor(_ read: LookPriceRead) -> some View {
        let price: Int = Int(amount)
        let get: Int = price - LookTrade.fee(on: price, percent: read.feePercent)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    label.lineLimit(1)
                    Spacer(minLength: MB.Space.s)
                    after(get).lineLimit(1)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    label
                    after(get)
                }
            }
            Text(StoreText.gold(price)).mbText(.displayFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("look-price")
            if read.ceiling > read.floor {
                MBSlider(value: $amount, range: Double(read.floor)...Double(read.ceiling), step: 1, label: way == .auction ? "Starting price in gold" : "Price in gold")
                    .accessibilityIdentifier("look-price-slider")
            }
            Text("Between \(read.floor.formatted()) and \(StoreText.gold(read.ceiling)) for this look.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        MBSegmented(selection: $way, items: Way.allCases, title: { (w: Way) -> String in w.rawValue }, style: .tabs, label: "How to sell",
                    identifier: { (w: Way) -> String in "look-way-" + (w == .price ? "price" : "auction") })
        if way == .auction {
            MBSegmented(selection: $hours, items: [1, 6, 24], title: { (h: Int) -> String in h == 1 ? "1 hour" : "\(h) hours" }, style: .tabs, label: "Length",
                        identifier: { (h: Int) -> String in "look-hours-\(h)" })
        }
        Text(terms).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        Button(way == .auction ? "Start at \(StoreText.gold(price))" : "List for \(StoreText.gold(price))") { ask(price) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .environment(\.mbButtonLoading, model.busy)
            .disabled(model.busy || !seeded)
            .accessibilityIdentifier("look-list")
    }

    private var label: some View { Text(way == .auction ? "Starting price" : "Your price").mbText(.name) }
    private func after(_ get: Int) -> some View { Text("You get \(StoreText.gold(get)) after the fee").mbText(.caption, color: MB.inkSoft) }

    private var terms: String {
        let days: Int = model.read?.days ?? 0
        if way == .auction { return "You cannot wear it while the auction runs. Once someone has bid it runs to the end." }
        return days > 0 ? "You cannot wear it while it is for sale. It comes back to you after \(Figures.counted(days, "day", "days")) if nobody buys it." : "You cannot wear it while it is for sale."
    }

    private func ask(_ price: Int) {
        let auction: Bool = way == .auction
        pending = PendingAction(title: auction ? "Auction the \(LookMarketWords.title(look))?" : "Sell the \(LookMarketWords.title(look))?",
                                message: "It comes off your player now. If it sells, it belongs to the buyer.",
                                button: auction ? "Start the auction" : "List it", alwaysAsk: true, run: { list(price) })
    }

    private func list(_ price: Int) {
        let length: Int? = way == .auction ? hours : nil
        Task {
            guard await model.list(look, price: price, hours: length) else { return }
            MBHaptics.play(.sealThud)
            store.show(length == nil ? "Listed for \(StoreText.gold(price))." : "The auction has started.", tone: "good")
            done()
        }
    }
}
