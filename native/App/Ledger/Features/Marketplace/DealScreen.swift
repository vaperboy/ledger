import SwiftUI
import GameCore
import Countries
import Simulation

struct DealSides: View {
    var other: String
    var online: Bool?
    var gapText: String
    var fraction: Double
    var leftLabel: String
    var left: String
    var rightLabel: String
    var right: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.s) {
                PlayerFace(identity: PlayerIdentity(id: other, name: other, isYou: false,
                                                    face: .seeded(colour: AvatarCatalog.colour(for: other), seed: ArtLibrary.initials(other), look: nil)), size: 44)
                Text("Deal with \(other)").mbText(.name)
                Spacer(minLength: 0)
                if let online { MBStatusPill(text: online ? "Online" : "Offline", state: online ? .live : .closed) }
            }
            Text(gapText).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            MBProgressBar(fraction: fraction, height: 8).accessibilityHidden(true)
            HStack(alignment: .top, spacing: MB.Space.m) {
                side(leftLabel, left)
                side(rightLabel, right)
            }
        }
    }

    private func side(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(.cardFigure).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CompanyDealScreen: View {
    var key: String
    var offerID: String
    var onClose: () -> Void
    @Environment(GameStore.self) private var store
    @State private var counter: Double = 0
    @State private var countering = false
    @State private var signing = false
    @State private var sending = false
    @State private var refusal: String?

    var body: some View {
        if let e = store.engine, let listing = e.myServerListings.first(where: { $0.key == key && $0.status == "open" }), let bid = listing.bids.first(where: { $0.id == offerID }) {
            content(e, listing, bid)
        } else {
            MBEmptyState.nothingFound(title: "This deal is closed.", actionTitle: "Back", action: onClose)
        }
    }

    private func content(_ e: GameEngine, _ listing: ServerMyListing, _ bid: ServerBid) -> some View {
        let ask: Double = bid.counter > 0 ? bid.counter : listing.ask
        let gap: Double = max(0, ask - bid.price)
        let high: Double = (listing.value * ServerBusinessListing.highestShare).rounded(.down)
        let whole: Bool = listing.share >= 1
        let counterProblem: String? = counter > bid.price && counter <= high ? nil : "Name a price between \(store.amount(bid.price)) and \(store.amount(high))."
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            DealSides(other: bid.name, online: nil, gapText: gap < 0.005 ? "You agree on \(store.amount(bid.price))" : "You are \(store.amount(gap)) apart",
                      fraction: ask > 0 ? min(1, bid.price / ask) : 0, leftLabel: "They offer", left: store.amount(bid.price), rightLabel: "You ask", right: store.amount(ask))
            MBRowStack(inset: 0) {
                if whole {
                    MBRow(title: "Team stays 90 days", subtitle: "The buyer cannot lay them off before then") {
                        MBStatusPill(text: "Included", state: .ok)
                    }
                }
                MBRow(title: "Pay on signing", subtitle: "Their money is already held") { MBStatusPill(text: "Agreed", state: .ok) }
                if listing.worth.debts > 0 { MBRow(title: "Debts go with it") { Text(store.amount(listing.worth.debts)).mbText(.rowFigure) } }
            }
            Button("Accept \(store.amount(bid.price))") { MBHaptics.play(.tick); signing = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(sending)
                .accessibilityIdentifier("deal-accept")
            if countering {
                MarketPriceField(symbol: e.homeCurrency.country.currencySymbol, value: $counter)
                if let counterProblem { Text(counterProblem).mbText(.caption, color: MB.inkSoft) }
                Button("Send price") { send(bid) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(sending || counterProblem != nil)
                    .accessibilityIdentifier("deal-counter-send")
            } else {
                HStack(spacing: MB.Space.s) {
                    if bid.roundsLeft > 0 {
                        Button("Name a price") {
                            counter = min(high, max(bid.price, ((bid.price + listing.ask) / 2).rounded()))
                            countering = true
                        }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("deal-counter")
                    }
                    Button("Refuse bid") { answer(bid, accept: false) }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel))
                        .accessibilityIdentifier("sell-refuse")
                }
                .frame(minHeight: 44)
                .disabled(sending)
            }
            Text("\(Figures.counted(bid.roundsLeft, "price round", "price rounds")) left").mbText(.caption, color: MB.inkSoft)
            if let refusal { Text(refusal).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(MB.Space.page)
        .navigationDestination(isPresented: $signing) {
            PaperSignPage(title: "Sale contract", heading: "Sell \(listing.name)") {
                SignPopup(title: "Sell \(listing.name)", to: bid.name, note: "Staff, stock, equipment, leases, loans and unpaid tax go with it. The buyer cannot lay the team off for 90 days.",
                          fee: store.amount(bid.price * listing.feeRate), wait: "at once", button: "Sign and sell", closesFirst: false,
                          onSend: { signing = false; answer(bid, accept: true) }, onClose: { signing = false })
            }
            .environment(store)
        }
        .accessibilityIdentifier("company-deal-screen")
    }

    private func send(_ bid: ServerBid) {
        let price: Double = counter
        run("Price sent to \(bid.name).") { await PlayerMarketGateway.shared.counterBid(store: store, offerID: bid.id, price: price, keepsTeam: true) }
        countering = false
    }

    private func answer(_ bid: ServerBid, accept: Bool) {
        run(accept ? "Sold to \(bid.name)." : "Bid refused.") { await PlayerMarketGateway.shared.answerBid(store: store, offerID: bid.id, accept: accept) }
    }

    private func run(_ success: String, _ work: @escaping () async -> String?) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            let why: String? = await work()
            sending = false
            refusal = why
            if why == nil {
                MBHaptics.play(.sealThud)
                store.show(success, tone: "good")
            } else {
                MBHaptics.play(.refuse)
            }
        }
    }
}

struct DealScreen: View {
    var dealID: String
    @ObservedObject var model: PlayerMarketModel
    var toSign = false
    var onClose: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var counter: Double = 0
    @State private var countering = false
    @State private var signing = false
    @State private var talking = false
    @State private var askedToSign = false

    private var deal: MarketDeal? { (model.state.incoming + model.state.outgoing).first { $0.id == dealID } }

    var body: some View {
        if let d = deal {
            content(d)
        } else {
            MBEmptyState.nothingFound(title: "This deal is closed.", actionTitle: "Back", action: onClose)
        }
    }

    private func money(_ value: Double, _ d: MarketDeal) -> String { store.marketShort(value, code: d.currency) }

    private func content(_ d: MarketDeal) -> some View {
        let ask: Double = d.finalPrice ?? d.specialPrice ?? d.listingPrice
        let offer: Double = d.finalPrice ?? d.price
        let gap: Double = max(0, ask - offer)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            DealSides(other: d.otherName, online: d.otherOnline, gapText: gap < 0.005 ? "You agree on \(money(ask, d))" : "You are \(money(gap, d)) apart",
                      fraction: ask > 0 ? min(1, offer / ask) : 0, leftLabel: d.isBuyer ? "You offer" : "They offer", left: money(offer, d),
                      rightLabel: d.isBuyer ? "They ask" : "You ask", right: money(ask, d))
            MBRowStack(inset: 0) {
                MBRow(title: d.title, subtitle: "Listed at \(money(d.listingPrice, d))", leading: { MarketThumb(source: MarketPictures.deal(d, listings: model.listings), icon: .cart) }) { EmptyView() }
                    .leadingPicture()
                MBRow(title: "Money", subtitle: "Held until there is an answer") { Text(money(offer, d)).mbText(.rowFigure) }
                if let special = d.specialPrice { MBRow(title: "Price just for this deal") { Text(money(special, d)).mbText(.rowFigure) } }
            }
            Button { talking = true } label: { Text("Chat with \(d.otherName)").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .overlay(alignment: .topTrailing) {
                    let n: Int = ChatUnreadCounts.shared.count(.deal(d.id))
                    if n > 0 { MBBadge(count: n).allowsHitTesting(false) }
                }
                .task { if let me = online.accountID { ChatUnreadCounts.shared.start(accountID: me) } }
                .accessibilityIdentifier("deal-open-chat")
            actions(d, ask: ask)
        }
        .padding(MB.Space.page)
        .navigationDestination(isPresented: $talking) {
            DealChatHost(deal: d.id, otherName: d.otherName)
                .environment(store)
                .environment(online)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
        .navigationDestination(isPresented: $signing) {
            PaperSignPage(title: "Sale contract", heading: "Sell \(d.title)") {
                SignPopup(title: "Sell \(d.title)", to: d.otherName, note: "The sale is final once you sign.",
                          fee: money((store.engine?.marketFeeRate ?? 0) * d.price, d), wait: "at once", button: "Sign and sell", closesFirst: false,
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
        .accessibilityIdentifier("deal-screen")
    }

    @ViewBuilder private func actions(_ d: MarketDeal, ask: Double) -> some View {
        if !d.isBuyer && d.status == "pending" {
            Button("Accept \(money(d.price, d))") { signing = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(model.busy)
                .accessibilityIdentifier("deal-accept")
            if countering {
                MarketPriceField(symbol: MBReceiptMoney.currency(d.currency, store)?.country.currencySymbol ?? "", value: $counter)
                Button("Send price") {
                    let price: Double = counter
                    countering = false
                    run("Price sent to \(d.otherName).") { await model.respond(d, reply: .discuss, price: price, store: store, online: online) }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .marketBlocked(counter <= d.price || counter >= d.listingPrice ? "Name a price between their offer and yours." : nil, store: store)
            } else {
                HStack(spacing: MB.Space.s) {
                    Button("Name a price") {
                        counter = ((d.price + d.listingPrice) / 2).rounded()
                        countering = true
                    }
                    .buttonStyle(MBQuietButtonStyle())
                    Button("Decline") { run("Declined.") { await model.respond(d, reply: .decline, price: nil, store: store, online: online) } }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel))
                }
                .frame(minHeight: 44)
                .disabled(model.busy)
            }
        } else if d.isBuyer && d.status == "discussing" {
            MarketAcceptBar(model: model, deal: d, identifier: "mk-deal-accept-\(d.id)")
            Button("No thanks") { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .frame(minHeight: 44)
                .disabled(model.busy)
        } else if d.isBuyer && d.isOpen {
            Button("Withdraw offer") { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .frame(minHeight: 44)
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
