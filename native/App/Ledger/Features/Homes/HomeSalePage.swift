import SwiftUI
import GameCore
import Simulation

struct HomeSaleSection: View {
    var kind = "home"
    let listingID: String
    var bought: (String) -> Void = { _ in }
    var changed: @MainActor () async -> Void = {}
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var sale: HomeSaleState?
    @State private var friends: [PlayerProfile] = []
    @State private var amount: Double = 0
    @State private var problem: String?
    @State private var paper: SalePaper?
    @State private var requestID = UUID().uuidString
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let sale {
                ListingMarketStrip(listingID: listingID, noun: kind == "home" ? "home" : kind, yours: sale.bid ?? sale.asking,
                                   yoursWhat: sale.bid == nil ? "Asking" : "Bid now")
                if sale.selling { seller(sale) } else { buyer(sale) }
                if !sale.selling { AuthorSafetyButton(author: ContentAuthor(kind: .home, ref: listingID, name: "the seller")) }
            }
            HomeNotice(text: problem)
        }
        .disabled(busy)
        .fullScreenCover(item: $paper) { (p: SalePaper) in
            SalePaperPage(paper: p) { paper = nil }
                .environment(store)
                .environment(online)
        }
        .task(id: listingID) { await load() }
    }

    private func money(_ v: Double) -> String { store.engine?.homeCurrency.compact(v) ?? "" }

    @ViewBuilder private func seller(_ sale: HomeSaleState) -> some View {
        HomeFigure(label: "Asking", value: money(sale.asking))
        if sale.status == "open", sale.offers.isEmpty, sale.bid == nil {
            MBHScroll {
                ForEach(["offers", sale.custom, "private"].uniqued(), id: \.self) { (method: String) in
                    MBChip(title: HomeSaleState.methodTitle(method), isSelected: sale.method == method) { choose(method) }
                }
            }
            if sale.method == "private" || !friends.isEmpty {
                ForEach(friends) { (friend: PlayerProfile) in
                    Button(friend.displayName) { send(.choose(method: "private", friendID: friend.id)) }.buttonStyle(MBQuietButtonStyle())
                }
            }
        }
        bidding(sale)
        if kind == "home" && sale.status == "open" { CityAgentRow(listingID: listingID) }
        ForEach(sale.offers) { (offer: HomeSaleOffer) in
            MBRow(title: offer.name ?? "A player", subtitle: offer.status == "countered" ? "You asked " + money(offer.counter ?? 0) : nil) {
                Text(money(offer.amount)).mbText(.rowFigure, color: MB.ink)
            }
            if offer.status == "open" {
                Button("Accept " + money(offer.amount)) {
                    ask("Accept the offer", "It is sold for " + money(offer.amount) + ".", "Accept", offer.amount, .answer(offerID: offer.id, action: "accept", counter: nil))
                }
                .buttonStyle(MBPrimaryButtonStyle())
                if let high = sale.high, high > offer.amount {
                    picker(offer.amount...high, label: "Your price")
                    Button("Ask " + money(clamped(offer.amount...high))) {
                        send(.answer(offerID: offer.id, action: "counter", counter: clamped(offer.amount...high)))
                    }
                    .buttonStyle(MBSecondaryButtonStyle())
                }
                Button("Refuse") { send(.answer(offerID: offer.id, action: "decline", counter: nil)) }.buttonStyle(MBQuietButtonStyle())
            }
        }
        if sale.isBidding, sale.status == "open", sale.secondsLeft == 0, sale.belowReserve == true, let bid = sale.bid {
            Button("Take " + money(bid)) { ask("Take the bid", "It is sold for " + money(bid) + ".", "Take it", bid, .seller(accept: true)) }
                .buttonStyle(MBPrimaryButtonStyle())
            Button("Refuse the bids") { send(.seller(accept: false)) }.buttonStyle(MBSecondaryButtonStyle())
        }
        if sale.status == "agreed" {
            HomeFigure(label: "Buyer pays within", value: HomeSaleState.timeLeft(sale.paySecondsLeft ?? 0))
        }
        if sale.status == "sold" { HomeFigure(label: "Sold for", value: money(sale.bid ?? sale.asking)) }
    }

    @ViewBuilder private func buyer(_ sale: HomeSaleState) -> some View {
        HomeFigure(label: "How it is sold", value: HomeSaleState.methodTitle(sale.method))
        if sale.status == "open", let low = sale.low, let high = sale.high, high > low {
            if sale.isBidding {
                bidding(sale)
                let from: Double = max(sale.nextBid ?? low, (sale.myMax ?? 0) + 1)
                if from <= high, (sale.secondsLeft ?? 0) > 0 {
                    picker(from...high, label: "Your highest bid")
                    let top: Double = clamped(from...high)
                    Button("Bid up to " + money(top)) {
                        let held: String = sale.method == "auction" ? "A tenth is held until the auction ends." : "The money is held until the bidding ends."
                        ask("Bid up to " + money(top), "We bid for you, one step at a time. " + held, "Bid", top, .bid(top, requestID: requestID))
                    }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("home-bid")
                }
            } else {
                Button("Buy for " + money(sale.asking)) { buy(sale.asking) }.buttonStyle(MBPrimaryButtonStyle())
                if let mine = sale.mine {
                    HomeFigure(label: "Your offer", value: money(mine.amount))
                    if mine.status == "countered", let counter = mine.counter {
                        Button("Pay " + money(counter)) {
                            ask("Accept the price", "You buy it for " + money(counter) + ".", "Buy", counter, .answer(offerID: mine.id, action: "accept_counter", counter: nil))
                        }
                        .buttonStyle(MBPrimaryButtonStyle())
                        Button("Say no") { send(.answer(offerID: mine.id, action: "decline_counter", counter: nil)) }.buttonStyle(MBSecondaryButtonStyle())
                    }
                    Button("Take your offer back") { send(.answer(offerID: mine.id, action: "withdraw", counter: nil)) }.buttonStyle(MBQuietButtonStyle())
                }
                picker(low...high, label: "Your offer")
                let offered: Double = clamped(low...high)
                Button("Offer " + money(offered)) {
                    ask("Make an offer", money(offered) + " is held until the seller answers. An accepted offer is final.", "Offer", offered, .offer(offered, requestID: requestID))
                }
                .buttonStyle(MBSecondaryButtonStyle())
                .accessibilityIdentifier("home-offer")
            }
        }
        if sale.status == "agreed", let rest = sale.restToPay {
            HomeFigure(label: "Time to pay", value: HomeSaleState.timeLeft(sale.paySecondsLeft ?? 0))
            Button("Pay the rest, " + money(rest)) { ask("Pay the rest", money(rest) + " and it is yours.", "Pay", rest, .pay) }
                .buttonStyle(MBPrimaryButtonStyle())
        }
    }

    @ViewBuilder private func bidding(_ sale: HomeSaleState) -> some View {
        if sale.isBidding, sale.status == "open" {
            if let bid = sale.bid { HomeFigure(label: sale.leading ? "You lead with" : "Highest bid", value: money(bid)) }
            if let top = sale.myMax { HomeFigure(label: "Your highest bid", value: money(top)) }
            HomeFigure(label: "Time left", value: (sale.secondsLeft ?? 0) > 0 ? HomeSaleState.timeLeft(sale.secondsLeft ?? 0) : "Closed")
        }
    }

    private func clamped(_ range: ClosedRange<Double>) -> Double { min(range.upperBound, max(range.lowerBound, amount.rounded())) }

    private func picker(_ range: ClosedRange<Double>, label: String) -> some View {
        MBSlider(value: Binding(get: { clamped(range) }, set: { (v: Double) in amount = v.rounded() }), range: range,
                 step: max(1, ((range.upperBound - range.lowerBound) / 100).rounded()), marks: [], label: label)
    }

    private func choose(_ method: String) {
        if method == "private" {
            Task {
                do {
                    friends = try await online.service.friends().friends
                    problem = nil
                } catch {
                    problem = OnlineWords.friendly(error)
                }
            }
        } else {
            friends = []
            send(.choose(method: method, friendID: nil))
        }
    }

    private var deedKey: String { (kind == "home" ? "listing." : "place.") + listingID }

    private func ask(_ title: String, _ message: String, _ button: String, _ amount: Double, _ step: HomeSaleStep) {
        openPaper(title, message, button, amount) { (signature: String) in send(step, then: keep(title, amount, signature)) }
    }

    private func keep(_ title: String, _ amount: Double, _ signature: String) -> @MainActor () -> Void {
        let heading: String = sale?.title ?? title
        let key: String = deedKey
        return { store.act { (e: inout GameEngine) in e.keepSignedDeed(title: title, heading: heading, party: "A player", amount: amount, key: key, signature: signature) } }
    }

    private func buy(_ price: Double) {
        openPaper("Buy for " + money(price), "You pay " + money(price) + " and it is yours.", "Buy", price) { (signature: String) in
            run(then: keep("Contract of sale", price, signature)) {
                if kind == "home" {
                    _ = try await online.service.buyPlayerHome(listingID, requestID: requestID)
                } else {
                    try await online.service.buyPlace(listingID, requestID: requestID)
                }
            }
        }
    }

    private func openPaper(_ title: String, _ message: String, _ button: String, _ amount: Double, _ act: @escaping @MainActor (String) -> Void) {
        paper = SalePaper(title: title, heading: sale?.title ?? "", message: message, button: "Sign and " + button.lowercased(), amount: money(amount), act: act)
    }

    private func send(_ step: HomeSaleStep, then done: (@MainActor () -> Void)? = nil) {
        run(then: done) { try await online.service.sale(kind, listingID, step: step) }
    }

    private func run(then done: (@MainActor () -> Void)? = nil, _ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        Task {
            do {
                try await work()
                problem = nil
                requestID = UUID().uuidString
                done?()
                MBHaptics.play(.sealThud)
            } catch {
                problem = (error as? OnlineError)?.errorDescription
            }
            await settle()
            await load()
            await changed()
            busy = false
        }
    }

    private func settle() async {
        await online.bookSettlements(store: store)
        guard kind == "home" else { return }
        let rows: [HomeListingRow] = (try? await online.service.myHomeListings()) ?? []
        if let row = rows.first(where: { $0.id == listingID && !$0.mine && $0.status == "sold" }),
           let key = await HomeSales.receive(row, store: store, service: online.service) {
            let old: String = deedKey
            store.act { (e: inout GameEngine) in e.rekeySignedDeeds(from: old, to: key) }
            bought(key)
        }
    }

    private func load() async {
        do {
            sale = try await online.service.sale(kind, listingID)
        } catch OnlineError.notFound {
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
        if amount == 0 { amount = sale?.asking ?? 0 }
    }
}

struct SalePaper: Identifiable {
    let id = UUID()
    var title: String
    var heading: String
    var message: String
    var button: String
    var amount: String
    var act: @MainActor (String) -> Void
}

struct SalePaperPage: View {
    let paper: SalePaper
    let close: () -> Void
    @Environment(GameStore.self) private var store
    @State private var signing = ContractSigning()
    @State private var stamped = false

    var body: some View {
        PaperSignPage(title: "Contract of sale", heading: paper.heading.isEmpty ? paper.title : paper.heading) {
            VStack(spacing: 0) {
                PaperRow(line: ContractRowLine("Amount", paper.amount))
            }
            Text(paper.message).mbFace(14, 400, MB.ink, .title).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.s) {
                Text("Draw your signature").mbFace(14, 600, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
                Button("Start over") { signing.ink = SignatureInk() }
                    .mbFace(13, 600, MB.brass)
                    .frame(minHeight: MB.Space.touch)
                    .disabled(signing.signed)
                    .accessibilityIdentifier("sale-sign-clear")
            }
            if signing.signed {
                PaperSignature(ink: signing.ink)
                    .overlay { if stamped { PaperStamp().mbSealLand(true) } }
                    .accessibilityIdentifier("sale-stamped")
            } else {
                MBSignaturePad(ink: $signing.ink)
                    .mbPaperInk()
            }
            HStack(spacing: MB.Space.s) {
                Text(store.engine?.state.player.name ?? "").mbFace(14, 400, MB.inkSoft, .title)
                Spacer(minLength: MB.Space.s)
                Text(today).mbFace(14, 400, MB.inkSoft, .title)
            }
            Button(paper.button) { sign() }
                .buttonStyle(BuildButtonStyle())
                .disabled(!signing.canSign)
                .accessibilityIdentifier("sale-sign")
        }
        .mbBack(close)
        .accessibilityIdentifier("sale-contract")
    }

    private var today: String { store.engine.map { (e: GameEngine) -> String in BuildText.day(e.state.contractDay) } ?? "" }

    private func sign() {
        let signed: Bool? = signing.sign { () -> Bool? in true }
        guard signed == true else { return }
        MBSound.play(.signature)
        Task { @MainActor in
            await MBMotion.sleep(MBMotion.medium)
            stamped = true
            await MBMotion.sleep(MBMotion.sweep)
            close()
            paper.act(signing.ink.encoded)
        }
    }
}

private extension Array where Element == String {
    func uniqued() -> [String] {
        var seen: Set<String> = []
        return filter { seen.insert($0).inserted }
    }
}
