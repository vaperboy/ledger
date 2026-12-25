import SwiftUI
import GameCore
import Countries
import PlayerMarket
import Simulation

private struct DealLine: Identifiable {
    var id: Int
    var when: String
    var label: String
    var figure: String
    var mine: Bool
}

struct DealScreen: View {
    var dealID: String
    @ObservedObject var model: PlayerMarketModel
    var toSign = false
    var onClose: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var naming = false
    @State private var signing = false
    @State private var talking = false
    @State private var askedToSign = false

    private var deal: MarketDeal? { (model.state.incoming + model.state.outgoing).first { $0.id == dealID } }

    var body: some View {
        if let d = deal {
            content(d)
        } else {
            MBScroll {
                MarketPageTitle(title: "This deal is closed")
                Button("Back to Deals", action: onClose)
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
            }
            .marketScreen(title: "Deal")
        }
    }

    private func money(_ v: Double, _ d: MarketDeal) -> String { store.dealMoney(v, code: d.currency) }
    private func first(_ d: MarketDeal) -> String { PlayerTradeWords.first(d.otherName) }
    private var now: Double { Date().timeIntervalSince1970 }

    private func kept(_ price: Double, _ d: MarketDeal) -> String {
        let amount: Double = store.dealAmount(price, code: d.currency)
        return store.unitPrice(amount - (store.engine?.marketSaleFee(on: amount) ?? 0))
    }

    private var feeText: String { Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0) }

    private func picture(_ d: MarketDeal) -> ArtSource? { MarketPictures.deal(d, listings: model.listings) }

    private func head(_ d: MarketDeal) -> MarketThingHead {
        let left: Int = PlayerTradeWords.toAnswer(d, now: now)
        let waiting: Bool = !DealWords.needsAnswer(d)
        let note: String = !d.isOpen ? "" : (waiting ? RealTimeWords.daysLeft(left) + " for " + first(d) : RealTimeWords.daysLeft(left) + " to answer")
        return MarketThingHead(source: picture(d), icon: .cart, title: d.title, lines: [d.isBuyer ? d.otherName + " sells it" : d.otherName + " wants to buy it"],
                               note: note, noteMark: d.isOpen ? .real : nil, noteTone: waiting ? MB.inkSoft : MB.caution)
    }

    private func title(_ d: MarketDeal) -> MarketPageTitle {
        switch d.status {
        case "pending":
            if d.isBuyer { return MarketPageTitle(title: first(d) + (d.kind == "offer" ? " has your offer" : " has your request"), line: "You get the answer in your Inbox.") }
            let gap: Double = max(0, d.listingPrice - d.price)
            return MarketPageTitle(title: gap < 0.005 ? "You agree on " + money(d.price, d) : "You are " + money(gap, d) + " apart")
        case "discussing":
            if !d.isBuyer { return MarketPageTitle(title: first(d) + " has your price", line: "You get the answer in your Inbox.") }
            let down: Double = max(0, d.listingPrice - (d.specialPrice ?? d.listingPrice))
            return MarketPageTitle(title: down < 0.005 ? first(d) + " made you a price" : first(d) + " came down " + money(down, d))
        case "accepted": return MarketPageTitle(title: d.isBuyer ? "It is yours" : "Sold to " + first(d))
        case "expired": return MarketPageTitle(title: "This deal ran out")
        default: return MarketPageTitle(title: "This deal is closed", line: d.status == "withdrawn" ? "The request was withdrawn." : "The answer was no.")
        }
    }

    private func lines(_ d: MarketDeal) -> [DealLine] {
        var all: [DealLine] = []
        let posted: Double? = model.listings.first { (l: PlayerListing) -> Bool in l.id == d.listingID }?.postedAt
        all.append(DealLine(id: 0, when: posted.map { PlayerTradeWords.ago($0, now: now) } ?? "", label: d.isBuyer ? first(d) + " asked" : "You asked",
                            figure: money(d.listingPrice, d), mine: !d.isBuyer))
        if d.kind == "offer" || !d.isBuyer {
            all.append(DealLine(id: 1, when: PlayerTradeWords.ago(d.createdAt, now: now), label: d.isBuyer ? "You offered" : first(d) + " offers",
                                figure: money(d.price, d), mine: d.isBuyer))
        }
        if let special = d.specialPrice {
            all.append(DealLine(id: 2, when: d.answeredAt.map { PlayerTradeWords.ago($0, now: now) } ?? "", label: d.isBuyer ? first(d) + "\u{2019}s price for you" : "Your price for " + first(d),
                                figure: money(special, d), mine: !d.isBuyer))
        }
        return all
    }

    private func content(_ d: MarketDeal) -> some View {
        let history: [DealLine] = lines(d)
        let face = PlayerFaceName(id: d.otherID, name: d.otherName, colour: nil)
        return MBScroll {
            head(d)
            title(d)
            ForEach(history) { (l: DealLine) in
                VStack(spacing: MB.Space.xs) {
                    if !l.when.isEmpty {
                        Text(l.when.prefix(1).uppercased() + l.when.dropFirst()).marketType(12, 700, MB.inkSoft).frame(maxWidth: .infinity)
                    }
                    MarketBubble(label: l.label, figure: l.figure, mine: l.mine, face: face)
                }
            }
            Button { talking = true } label: {
                MBRow(title: "Messages with " + first(d), chevron: true) {
                    let n: Int = ChatUnreadCounts.shared.count(.deal(d.id))
                    if n > 0 { MBBadge(count: n) }
                }
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("deal-open-chat")
        }
        .marketBottom { actions(d) }
        .marketReportable(ContentAuthor(kind: .player, ref: d.otherID, name: d.otherName, about: d.title))
        .marketScreen(title: d.otherName)
        .task { if let me = online.accountID { ChatUnreadCounts.shared.start(accountID: me) } }
        .navigationDestination(isPresented: $talking) {
            DealChatHost(deal: d.id, otherName: d.otherName)
                .environment(store)
                .environment(online)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
        .navigationDestination(isPresented: $naming) {
            NamePricePage(model: model, deal: d, head: head(d), done: { naming = false })
                .environment(store)
                .environment(online)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
        .navigationDestination(isPresented: $signing) {
            PaperSignPage(title: "Sale contract", heading: "Sell \(d.title)") {
                SignPopup(title: "Sell \(d.title)", to: d.otherName, note: "The sale is final once you sign. You get " + kept(d.price, d) + " at once.",
                          fee: store.unitPrice(store.engine?.marketSaleFee(on: store.dealAmount(d.price, code: d.currency)) ?? 0), wait: "at once", button: "Sign and sell", closesFirst: false,
                          onSend: { signing = false; run("Sold to \(d.otherName).") { await model.respond(d, reply: .accept, price: nil, store: store, online: online) } },
                          onClose: { signing = false })
            }
            .environment(store)
            .environment(online)
        }
        .onAppear {
            guard toSign, !askedToSign, !d.isBuyer, d.status == "pending" else { return }
            askedToSign = true
            signing = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deal-screen")
    }

    @ViewBuilder private func actions(_ d: MarketDeal) -> some View {
        if !d.isBuyer && d.status == "pending" {
            MarketLine(label: "You get, after the " + feeText + " fee", value: kept(d.price, d))
            Button("Accept " + money(d.price, d)) { signing = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(model.busy)
                .accessibilityIdentifier("deal-accept")
            HStack(spacing: MB.Space.s) {
                if CounterPrice.range(offer: d.price, asking: d.listingPrice) != nil {
                    Button("Name a price") { naming = true }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("deal-counter")
                }
                Button("Decline") { run("Declined.") { await model.respond(d, reply: .decline, price: nil, store: store, online: online) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
            }
            .disabled(model.busy)
        } else if !d.isBuyer && d.status == "discussing" {
            if let special = d.specialPrice { MarketLine(label: "You get, if " + first(d) + " says yes", value: kept(special, d)) }
            Button("Back to Deals", action: onClose)
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
        } else if d.isBuyer && d.status == "discussing" {
            MarketNote(text: store.unitPrice(store.dealShare(d).held) + " is held already. No thanks gives it back.")
            PlayerAcceptButton(model: model, deal: d, identifier: "mk-deal-accept-\(d.id)") { (_: PlayerBoughtReceipt) in
                store.show(d.title + " is yours. It is with your things now.", tone: "good")
            }
            Button("No thanks") { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(model.busy)
        } else if d.isBuyer && d.isOpen {
            Button("Withdraw") { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(model.busy)
        }
    }

    private func run(_ success: String, _ work: @escaping () async -> MarketWrite) {
        Task { @MainActor in
            switch await work() {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                MBHaptics.play(.sealThud)
                store.show(success, tone: "good")
            case .answered:
                break
            }
        }
    }
}

struct NamePricePage: View {
    @ObservedObject var model: PlayerMarketModel
    let deal: MarketDeal
    let head: MarketThingHead
    var done: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var chosen: Double?

    private var first: String { PlayerTradeWords.first(deal.otherName) }
    private var range: ClosedRange<Double> { CounterPrice.range(offer: deal.price, asking: deal.listingPrice) ?? deal.price...deal.price }
    private var value: Double { chosen ?? CounterPrice.suggested(offer: deal.price, asking: deal.listingPrice) ?? deal.price }
    private func money(_ v: Double) -> String { store.dealMoney(v, code: deal.currency) }
    private func clamp(_ v: Double) -> Double { min(max(v, range.lowerBound), range.upperBound) }

    private var shownNumber: String {
        String(Int(saturating: (store.engine?.serverAmount(store.dealAmount(value, code: deal.currency), currency: store.engine?.homeCurrencyCode ?? deal.currency) ?? value).rounded()))
    }

    private func typed(_ number: Double) -> Double {
        guard let e = store.engine else { return number }
        return e.serverAmount(e.internalAmount(number, currency: e.homeCurrencyCode), currency: deal.currency).rounded()
    }

    var body: some View {
        let step: Double = CounterPrice.step(asking: deal.listingPrice)
        let amount: Double = store.dealAmount(value, code: deal.currency)
        let fee: Double = store.engine?.marketSaleFee(on: amount) ?? 0
        let inside: Bool = range.contains(value)
        MBScroll {
            head
            MarketPageTitle(title: "What would you sell it for?", line: "You name one price. " + first + " says yes or no.")
            MarketPriceStepper(text: money(value), typed: shownNumber, identifier: "deal-price",
                               lower: { chosen = clamp(value - step) }, raise: { chosen = clamp(value + step) }, enter: { (v: Double) in chosen = typed(v) })
            MBSlider(value: Binding(get: { clamp(value) }, set: { (v: Double) in chosen = clamp((v / step).rounded() * step) }), range: range, step: step, marks: [], label: "Your price")
            HStack(alignment: .top) {
                end(money(range.lowerBound), "lowest", .leading)
                Spacer(minLength: MB.Space.s)
                end(money(range.upperBound), "highest", .trailing)
            }
            MarketLines {
                MarketLine(label: "More than " + first + " offers", value: money(value - deal.price))
                MarketLine(label: "Sales fee, " + Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0), value: "\u{2212}" + store.unitPrice(fee))
                MarketLine(label: "You get", value: store.unitPrice(amount - fee), tint: MB.gain, strong: true)
            }
        }
        .marketBottom {
            if !inside { MarketNote(text: "Name a price from " + money(range.lowerBound) + " to " + money(range.upperBound), tone: MB.caution) }
            Button { send() } label: { MarketBusyLabel(title: "Send price", busy: model.busy) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(!inside || model.busy)
                .accessibilityIdentifier("deal-counter-send")
        }
        .marketScreen(title: "Name a price")
    }

    private func end(_ figure: String, _ word: String, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(figure).marketType(13, 700)
            Text(word).marketType(12, 400, MB.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }

    private func send() {
        let price: Double = value
        Task { @MainActor in
            switch await model.respond(deal, reply: .discuss, price: price, store: store, online: online) {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                store.show("Price sent to \(deal.otherName).", tone: "good")
                done()
            case .answered:
                done()
            }
        }
    }
}
