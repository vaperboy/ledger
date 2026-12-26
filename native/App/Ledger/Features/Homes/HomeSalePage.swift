import SwiftUI
import GameCore
import Countries
import Simulation

enum SaleStage: Equatable {
    case forSale
    case youOffered(Double)
    case priceBack(offered: Double, wanted: Double)
    case noBids
    case highestBid(Double)
    case winning(Double)
    case waitingForSeller(Double)
    case payRest(Double)
    case noOffers
    case offerIn(name: String?, amount: Double)
    case youAsked(name: String?, amount: Double)
    case roundRunning(Double)
    case takeTheBid(Double)
    case buyerPays(Double)
    case sold(Double)
    case closed

    static func of(_ s: HomeSaleState) -> SaleStage {
        if s.status == "sold" { return .sold(s.bid ?? s.asking) }
        if s.status == "agreed" {
            if s.selling { return .buyerPays(s.bid ?? s.asking) }
            return s.restToPay.map { SaleStage.payRest($0) } ?? .closed
        }
        guard s.status == "open" else { return .closed }
        let timeUp: Bool = s.isBidding && s.secondsLeft == 0
        if s.selling {
            if let bid = s.bid { return timeUp && s.belowReserve == true ? .takeTheBid(bid) : .roundRunning(bid) }
            if let offer = s.offers.first(where: { $0.status == "open" }) { return .offerIn(name: offer.name, amount: offer.amount) }
            if let asked = s.offers.first(where: { $0.status == "countered" }) { return .youAsked(name: asked.name, amount: asked.counter ?? asked.amount) }
            return s.isBidding ? .noBids : .noOffers
        }
        if s.isBidding {
            guard let bid = s.bid else { return .noBids }
            if timeUp { return s.leading && s.belowReserve == true ? .waitingForSeller(bid) : .closed }
            return s.leading ? .winning(bid) : .highestBid(bid)
        }
        if let mine = s.mine {
            if mine.status == "countered", let counter = mine.counter { return .priceBack(offered: mine.amount, wanted: counter) }
            if mine.status == "open" { return .youOffered(mine.amount) }
        }
        return .forSale
    }

    func headline(asking: Double, money: (Double) -> String) -> String {
        switch self {
        case .forSale: return "For sale at \(money(asking))"
        case .youOffered(let amount): return "You offered \(money(amount))"
        case .priceBack(_, let wanted): return "The seller wants \(money(wanted))"
        case .noBids: return "No bids yet"
        case .highestBid(let bid): return "Highest bid \(money(bid))"
        case .winning(let bid): return "You are winning at \(money(bid))"
        case .waitingForSeller: return "Yours, if the seller says yes"
        case .payRest: return "You won. Pay the rest now"
        case .noOffers: return "No offers yet"
        case .offerIn(let name, let amount): return "\(name ?? "A player") offers \(money(amount))"
        case .youAsked(let name, let amount): return "You asked \(name ?? "the buyer") for \(money(amount))"
        case .roundRunning(let bid): return bid >= asking ? "More than you asked" : "Highest bid \(money(bid))"
        case .takeTheBid(let bid): return "The best bid is \(money(bid))"
        case .buyerPays(let bid): return "The winner bid \(money(bid))"
        case .sold(let price): return "Sold for \(money(price))"
        case .closed: return "This sale is over"
        }
    }

    static func canWithdraw(_ s: HomeSaleState) -> Bool {
        s.selling && s.status == "open" && (s.bid ?? 0) < s.asking
    }
}

struct SaleAmountPicker: View {
    @Binding var amount: Double
    var range: ClosedRange<Double>
    var low: String
    var high: String
    @Environment(GameStore.self) private var store
    @State private var typed = ""
    @FocusState private var typing: Bool

    private var rate: Double { store.engine?.homeCurrency.rate ?? 1 }
    private var step: Double { max(rate, ((range.upperBound - range.lowerBound) / 100).rounded()) }
    private var value: Double { min(range.upperBound, max(range.lowerBound, amount)) }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.m) {
                round(.minus, "Less", "sale-less") { amount = max(range.lowerBound, value - step) }
                Group {
                    if typing {
                        TextField("", text: $typed)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .focused($typing)
                            .onChange(of: typed) { _, now in
                                if let number = Double(now.filter(\.isNumber)) { amount = number * rate }
                            }
                    } else {
                        Button(store.engine?.homeCurrency.amount(value) ?? "") {
                            typed = String(Int((value / rate).rounded()))
                            typing = true
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityHint("Type the number")
                    }
                }
                .mbText(.bigFigure, color: MB.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .accessibilityIdentifier("sale-amount")
                round(.plus, "More", "sale-more") { amount = min(range.upperBound, value + step) }
            }
            MBSlider(value: Binding(get: { value }, set: { (v: Double) in amount = v.rounded() }), range: range, step: step, marks: [], label: "Price")
            HStack(alignment: .top) {
                Text(low).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(high).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing)
            }
        }
        .onChange(of: typing) { _, now in
            if !now { amount = value }
        }
    }

    private func round(_ icon: MBIcon, _ label: String, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            typing = false
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.m, color: MB.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(MBInk(MB.well)))
                .contentShape(Circle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

enum SalePicture {
    case photo(ArtSource?)
    case plot(String)
}

struct SaleSubject {
    var kind: String
    var listingID: String
    var title: String
    var picture: SalePicture
    var facts: [(value: String, label: String)] = []
    var seller: String
    var mine: Bool
    var asking: Double
    var package: HomePackage? = nil
}

private enum SaleStepPage: Equatable {
    case main, offer, bid, ask(offerID: String, offered: Double), facts, rooms

    var title: String? {
        switch self {
        case .main: return nil
        case .offer: return "Your offer"
        case .bid: return "Your limit"
        case .ask: return "Ask for more"
        case .facts: return "Price and seller"
        case .rooms: return "The rooms"
        }
    }
}

struct SaleListingPage: View {
    let subject: SaleSubject
    var bought: (String) -> Void = { _ in }
    var changed: @MainActor () async -> Void = {}
    var withdraw: @MainActor () async throws -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @State private var sale: HomeSaleState?
    @State private var gone = false
    @State private var friends: [PlayerProfile]?
    @State private var friend: String?
    @State private var choosingFriend = false
    @State private var amount: Double = 0
    @State private var problem: String?
    @State private var paper: SalePaper?
    @State private var requestID = UUID().uuidString
    @State private var busy = false
    @State private var withdrawn = false
    @State private var page: SaleStepPage = .main

    var body: some View {
        MBScroll {
            if gone {
                picture(tag: nil).opacity(0.5)
                title("Somebody was faster", "That one is no longer for sale.")
                Button("See other places for sale") { dismiss() }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("sale-others")
            } else if let sale {
                switch page {
                case .main: main(sale)
                case .offer: offerPage(sale)
                case .bid: bidPage(sale)
                case .ask(let id, let offered): askPage(sale, offerID: id, offered: offered)
                case .facts: factsPage(sale)
                case .rooms: if let package = subject.package { HomeListingRooms(package: package) }
                }
            } else if problem == nil {
                picture(tag: subject.mine ? "Yours" : nil)
                title(subject.title, "Loading the price.")
            } else {
                Button("Try again") { Task { await load() } }.buttonStyle(MBPrimaryButtonStyle())
            }
            HomeNotice(text: problem)
        }
        .disabled(busy)
        .mbScreen(title: page.title ?? subject.title)
        .mbBack(stepBack)
        .swipeBackEnabled(canStep: { page != .main }, step: { page = .main })
        .fullScreenCover(item: $paper) { (p: SalePaper) in
            SalePaperPage(paper: p) { paper = nil }
                .environment(store)
                .environment(online)
        }
        .task(id: subject.listingID) { await load() }
    }

    private var stepBack: (() -> Void)? {
        guard page != .main else { return nil }
        return { page = .main }
    }

    private func money(_ v: Double) -> String { store.engine?.homeCurrency.compact(v) ?? "" }

    private func clamped(_ range: ClosedRange<Double>) -> Double { min(range.upperBound, max(range.lowerBound, amount.rounded())) }

    private func open(_ next: SaleStepPage, start: Double) {
        MBHaptics.play(.tick)
        amount = start
        page = next
    }

    @ViewBuilder private func picture(tag: String?) -> some View {
        Group {
            switch subject.picture {
            case .photo(let source): HomePhoto(source: source, ratio: 1.6, fills: true)
            case .plot(let seed): PlotBanner(placeID: seed, squareMetres: 400, pieces: [], narrow: false, height: 200)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let tag {
                Text(tag).mbText(.caption, color: MB.ink).padding(.horizontal, MB.Space.m).padding(.vertical, MB.Space.xs)
                    .background(Capsule().fill(MBInk(MB.well))).padding(MB.Space.s)
            }
        }
    }

    private func title(_ headline: String, _ sentence: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(headline).mbText(.screenTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !sentence.isEmpty { Text(sentence).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sentence(_ sale: HomeSaleState, _ stage: SaleStage) -> String {
        let left: String = HomeSaleState.timeLeft(sale.secondsLeft ?? 0)
        switch stage {
        case .forSale: return ""
        case .youOffered: return "We tell you when the seller answers. If another player offers too, a bidding round starts."
        case .priceBack(let offered, let wanted): return "That is \(money(wanted - offered)) more than you offered."
        case .noBids: return "\(left) left. The highest bid wins."
        case .highestBid: return "\(left) left. The highest bid wins."
        case .winning: return "\(left) left. If others bid more, we bid for you up to \(money(sale.myMax ?? 0))."
        case .waitingForSeller(let bid): return "Your \(money(bid)) is the highest bid. It is under the asking price of \(money(sale.asking)), so the seller decides."
        case .payRest: return "\(HomeSaleState.timeLeft(sale.paySecondsLeft ?? 0)) left, or you lose what you paid."
        case .noOffers, .offerIn, .youAsked: return "You ask \(money(sale.asking))."
        case .roundRunning: return "The bidding round is open for \(left). You ask \(money(sale.asking))."
        case .takeTheBid: return "The bidding has closed. You asked \(money(sale.asking))."
        case .buyerPays: return "The buyer has \(HomeSaleState.timeLeft(sale.paySecondsLeft ?? 0)) to pay the rest."
        case .sold: return sale.selling ? "The buyer has paid. The money is in your bank." : ""
        case .closed: return ""
        }
    }

    @ViewBuilder private func main(_ sale: HomeSaleState) -> some View {
        let stage: SaleStage = SaleStage.of(sale)
        picture(tag: tag(sale, stage))
        title(stage.headline(asking: sale.asking, money: money), sentence(sale, stage))
        if !subject.facts.isEmpty, !sale.selling { facts(sale) }
        actions(sale, stage)
        if sale.selling { sellerRows(sale) } else { buyerRows(sale) }
    }

    private func tag(_ sale: HomeSaleState, _ stage: SaleStage) -> String? {
        if withdrawn { return "Off the market" }
        if case .sold = stage { return "Sold" }
        return sale.selling ? "Yours" : nil
    }

    private func facts(_ sale: HomeSaleState) -> some View {
        let all: [(value: String, label: String)] = subject.facts + [(HomeSaleState.methodTitle(sale.method), "how it is sold")]
        return HStack(alignment: .top, spacing: MB.Space.m) {
            ForEach(Array(all.enumerated()), id: \.offset) { (_: Int, fact: (value: String, label: String)) in
                VStack(alignment: .leading, spacing: 0) {
                    Text(fact.value).mbText(.rowFigure, color: MB.ink).lineLimit(2).minimumScaleFactor(0.7)
                    Text(fact.label).mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func actions(_ sale: HomeSaleState, _ stage: SaleStage) -> some View {
        switch stage {
        case .forSale:
            Button("Buy for " + money(sale.asking)) { buy(sale.asking) }.buttonStyle(MBPrimaryButtonStyle())
            if let low = sale.low, let high = sale.high, high > low {
                Button("Offer another price") { open(.offer, start: sale.asking) }
                    .buttonStyle(MBSecondaryButtonStyle())
                    .accessibilityIdentifier("home-offer")
            }
        case .youOffered(let offered):
            if let mine = sale.mine {
                row("Take your offer back", "You get your held money back", "sale-withdraw-offer") {
                    send(.answer(offerID: mine.id, action: "withdraw", counter: nil))
                }
            }
            row("Change your offer", "Offer another price", "home-offer") { open(.offer, start: offered) }
            row("Buy it now", "Pay the full \(money(sale.asking))", "sale-buy-now") { buy(sale.asking) }
        case .priceBack(let offered, let wanted):
            if let mine = sale.mine {
                Button("Pay " + money(wanted)) {
                    ask("Accept the price", "You buy it for " + money(wanted) + ".", "Buy", wanted, .answer(offerID: mine.id, action: "accept_counter", counter: nil))
                }
                .buttonStyle(MBPrimaryButtonStyle())
                Button("Say no") { send(.answer(offerID: mine.id, action: "decline_counter", counter: nil)) }.buttonStyle(MBSecondaryButtonStyle())
                Button("Offer another price") { open(.offer, start: offered) }.buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("home-offer")
                Text("Say no, and you get your \(money(offered)) back.").mbText(.caption, color: MB.inkSoft)
            }
        case .noBids, .highestBid, .winning:
            if !sale.selling, bidRange(sale) != nil {
                Button(sale.myMax == nil ? "Bid" : "Raise your limit") { open(.bid, start: bidRange(sale)?.lowerBound ?? 0) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("home-bid")
            }
            if let top = sale.myMax { HomeFigure(label: "Held until the bidding ends", value: money(top)) }
        case .payRest(let rest):
            Button("Pay the rest, " + money(rest)) { ask("Pay the rest", money(rest) + " and it is yours.", "Pay", rest, .pay) }
                .buttonStyle(MBPrimaryButtonStyle())
        case .noOffers:
            methods(sale)
        case .offerIn(_, let offered):
            if let offer = sale.offers.first(where: { $0.status == "open" }) {
                Button("Accept " + money(offered)) {
                    ask("Accept the offer", "It is sold for " + money(offered) + ".", "Accept", offered, .answer(offerID: offer.id, action: "accept", counter: nil))
                }
                .buttonStyle(MBPrimaryButtonStyle())
                if let high = sale.high, high > offered {
                    Button("Ask for more") { open(.ask(offerID: offer.id, offered: offered), start: sale.asking) }.buttonStyle(MBSecondaryButtonStyle())
                }
                Button("Refuse") { send(.answer(offerID: offer.id, action: "decline", counter: nil)) }.buttonStyle(MBQuietButtonStyle())
            }
        case .takeTheBid(let bid):
            Button("Take " + money(bid)) { ask("Take the bid", "It is sold for " + money(bid) + ".", "Take it", bid, .seller(accept: true)) }
                .buttonStyle(MBPrimaryButtonStyle())
            Button("Refuse the bids") { send(.seller(accept: false)) }.buttonStyle(MBSecondaryButtonStyle())
        case .sold:
            if sale.selling {
                Button("See your homes") { store.openAllHomes() }.buttonStyle(MBPrimaryButtonStyle())
            }
        case .waitingForSeller, .youAsked, .roundRunning, .buyerPays, .closed:
            EmptyView()
        }
    }

    @ViewBuilder private func methods(_ sale: HomeSaleState) -> some View {
        let all: [String] = ["offers", sale.custom, "private"].uniqued()
        let current: String = choosingFriend ? "private" : sale.method
        Text("How do you want to sell?").mbText(.name, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
        MBHScroll {
            ForEach(all, id: \.self) { (method: String) in
                MBChip(title: HomeSaleState.methodTitle(method), isSelected: current == method) { choose(method) }
            }
        }
        if choosingFriend {
            if let friends, friends.isEmpty {
                Text("You have no friends in the game yet. Add one, and you can offer it to them.").mbText(.caption, color: MB.inkSoft)
                Button("Find friends") { store.openFriends() }.buttonStyle(MBPrimaryButtonStyle())
            } else if let friends {
                Text("Only the friend you pick can buy it.").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                ForEach(friends) { (person: PlayerProfile) in
                    Button { friend = person.id } label: {
                        MBRow(title: person.displayName) { if friend == person.id { MBIconView(.check, size: MB.Icon.s, color: MB.gain) } }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityAddTraits(friend == person.id ? .isSelected : [])
                }
                if let chosen = friends.first(where: { $0.id == friend }) {
                    Button("Offer it to " + chosen.displayName) { send(.choose(method: "private", friendID: chosen.id)) }.buttonStyle(MBPrimaryButtonStyle())
                }
            }
        }
    }

    @ViewBuilder private func sellerRows(_ sale: HomeSaleState) -> some View {
        if sale.status == "open" {
            if subject.kind == "home" { CityAgentRow(listingID: subject.listingID) }
            row("Price and rooms", "The usual price, and what others see", "sale-facts") { open(.facts, start: amount) }
        }
        if SaleStage.canWithdraw(sale) && !withdrawn {
            Button("Take it off the market") { takeOff() }.buttonStyle(MBQuietButtonStyle()).accessibilityIdentifier("sale-take-off")
        }
    }

    @ViewBuilder private func buyerRows(_ sale: HomeSaleState) -> some View {
        if subject.package != nil {
            row("The rooms", "All furnished, just as they look", "sale-rooms") { open(.rooms, start: amount) }
        }
        row(subject.seller, "Seller. Price facts and reporting", "sale-seller") { open(.facts, start: amount) }
    }

    private func row(_ title: String, _ detail: String, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { PlotMoreRow(icon: nil, title: title, detail: detail) }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
    }

    private func bidRange(_ sale: HomeSaleState) -> ClosedRange<Double>? {
        guard sale.isBidding, sale.status == "open", (sale.secondsLeft ?? 0) > 0, let low = sale.low, let high = sale.high else { return nil }
        let from: Double = max(sale.nextBid ?? low, (sale.myMax ?? 0) + 1)
        return from <= high ? from...high : nil
    }

    @ViewBuilder private func offerPage(_ sale: HomeSaleState) -> some View {
        if let low = sale.low, let high = sale.high, high > low {
            title("What will you offer?", "\(subject.seller) asks \(money(sale.asking)).")
            SaleAmountPicker(amount: $amount, range: low...high, low: "\(money(low)) lowest allowed", high: "\(money(high)) highest allowed")
            HomeFigure(label: "You have", value: money(store.engine?.state.cash ?? 0))
            let offered: Double = clamped(low...high)
            Text("The money is held until the seller answers. If another player has offered too, a bidding round starts and this is your first bid.")
                .mbText(.caption, color: MB.inkSoft)
            Button("Offer " + money(offered)) {
                ask("Make an offer", money(offered) + " is held until the seller answers. An accepted offer is final.", "Offer", offered, .offer(offered, requestID: requestID))
            }
            .buttonStyle(MBPrimaryButtonStyle())
            .accessibilityIdentifier("home-offer-send")
        }
    }

    @ViewBuilder private func bidPage(_ sale: HomeSaleState) -> some View {
        if let range = bidRange(sale) {
            title("How high will you go?", "We bid for you, one step at a time.")
            SaleAmountPicker(amount: $amount, range: range, low: "\(money(range.lowerBound)) next bid", high: "\(money(range.upperBound)) highest allowed")
            let top: Double = clamped(range)
            let held: String = sale.method == "auction" ? "Only a tenth is held until the auction ends." : "The money is held until the bidding ends."
            Text(held).mbText(.caption, color: MB.inkSoft)
            Button("Bid up to " + money(top)) {
                ask("Bid up to " + money(top), "We bid for you, one step at a time. " + held, "Bid", top, .bid(top, requestID: requestID))
            }
            .buttonStyle(MBPrimaryButtonStyle())
            .accessibilityIdentifier("home-bid-send")
        }
    }

    @ViewBuilder private func askPage(_ sale: HomeSaleState, offerID: String, offered: Double) -> some View {
        if let high = sale.high, high > offered {
            title("What do you want for it?", "You are offered \(money(offered)).")
            SaleAmountPicker(amount: $amount, range: offered...high, low: "\(money(offered)) the offer", high: "\(money(high)) highest allowed")
            let wanted: Double = clamped(offered...high)
            Button("Ask " + money(wanted)) {
                page = .main
                send(.answer(offerID: offerID, action: "counter", counter: wanted))
            }
            .buttonStyle(MBPrimaryButtonStyle())
        }
    }

    @ViewBuilder private func factsPage(_ sale: HomeSaleState) -> some View {
        title(subject.title, "For sale at \(money(sale.asking)).")
        ListingMarketStrip(listingID: subject.listingID, noun: subject.kind, yours: sale.bid ?? sale.asking, yoursWhat: sale.bid == nil ? "Asking" : "Bid now")
        HomeFigure(label: "How it is sold", value: HomeSaleState.methodTitle(sale.method))
        if !sale.selling {
            HomeFigure(label: "The seller", value: subject.seller)
            AuthorSafetyButton(author: ContentAuthor(kind: .home, ref: subject.listingID, name: subject.seller))
        } else if let package = subject.package {
            HomeListingRooms(package: package)
        }
    }

    private func choose(_ method: String) {
        if method == "private" {
            choosingFriend = true
            Task {
                do {
                    friends = try await online.service.friends().friends
                    problem = nil
                } catch {
                    problem = OnlineWords.friendly(error)
                }
            }
        } else {
            choosingFriend = false
            send(.choose(method: method, friendID: nil))
        }
    }

    private var deedKey: String { (subject.kind == "home" ? "listing." : "place.") + subject.listingID }

    private func ask(_ title: String, _ message: String, _ button: String, _ amount: Double, _ step: HomeSaleStep) {
        openPaper(title, message, button, amount) { (signature: String) in
            page = .main
            send(step, then: keep(title, amount, signature))
        }
    }

    private func keep(_ title: String, _ amount: Double, _ signature: String) -> @MainActor () -> Void {
        let heading: String = sale?.title ?? title
        let key: String = deedKey
        return { store.act { (e: inout GameEngine) in e.keepSignedDeed(title: title, heading: heading, party: subject.seller, amount: amount, key: key, signature: signature) } }
    }

    private func buy(_ price: Double) {
        openPaper("Buy for " + money(price), "You pay " + money(price) + " and it is yours.", "Buy", price) { (signature: String) in
            run(then: keep("Contract of sale", price, signature)) {
                if subject.kind == "home" {
                    _ = try await online.service.buyPlayerHome(subject.listingID, requestID: requestID)
                } else {
                    try await online.service.buyPlace(subject.listingID, requestID: requestID)
                }
            }
        }
    }

    private func openPaper(_ title: String, _ message: String, _ button: String, _ amount: Double, _ act: @escaping @MainActor (String) -> Void) {
        paper = SalePaper(title: title, heading: sale?.title ?? "", message: message, button: "Sign and " + button.lowercased(), amount: money(amount), act: act)
    }

    private func send(_ step: HomeSaleStep, then done: (@MainActor () -> Void)? = nil) {
        run(then: done) { try await online.service.sale(subject.kind, subject.listingID, step: step) }
    }

    private func takeOff() {
        busy = true
        Task {
            do {
                try await withdraw()
                withdrawn = true
                problem = nil
            } catch {
                problem = OnlineWords.friendly(error)
            }
            await load()
            await changed()
            busy = false
        }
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
        guard subject.kind == "home" else { return }
        let rows: [HomeListingRow] = (try? await online.service.myHomeListings()) ?? []
        if let row = rows.first(where: { $0.id == subject.listingID && !$0.mine && $0.status == "sold" }),
           let key = await HomeSales.receive(row, store: store, service: online.service) {
            let old: String = deedKey
            store.act { (e: inout GameEngine) in e.rekeySignedDeeds(from: old, to: key) }
            bought(key)
        }
    }

    private func load() async {
        do {
            sale = try await online.service.sale(subject.kind, subject.listingID)
            gone = false
        } catch OnlineError.notFound {
            if sale == nil { gone = true }
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }
}

struct SalePaper: Identifiable {
    let id = UUID()
    var title: String
    var heading: String
    var message: String
    var button: String
    var amount: String
    var document = "Contract of sale"
    var act: @MainActor (String) -> Void

    init(title: String, heading: String, message: String, button: String, amount: String, document: String = "Contract of sale", act: @escaping @MainActor (String) -> Void) {
        self.title = title
        self.heading = heading
        self.message = message
        self.button = button
        self.amount = amount
        self.document = document
        self.act = act
    }
}

struct SalePaperPage: View {
    let paper: SalePaper
    let close: () -> Void
    @Environment(GameStore.self) private var store
    @State private var signing = ContractSigning()
    @State private var stamped = false

    var body: some View {
        PaperSignPage(title: paper.document, heading: paper.heading.isEmpty ? paper.title : paper.heading) {
            VStack(spacing: 0) {
                PaperRow(line: ContractRowLine("Amount", paper.amount))
            }
            Text(paper.message).mbFace(14, 400, MB.ink, .title).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.s) {
                Text("Draw your signature").mbFace(14, 600, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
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
