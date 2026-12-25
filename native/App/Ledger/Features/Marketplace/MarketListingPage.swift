import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import Simulation

struct MarketPageSummary: ScreenSummary {
    var row: MarketListingRow?
    var total = 0.0
    var shipping = 0.0
    var deliveryDays = 0
    var refusal: String?
    var moves: MarketBusinessMoves?
    var limit = 1
    var room: Int?
    var lotUsed = 0
    var lotSpaces = 0

    static func make(_ e: GameEngine, listingID: Int, quantity: Int) -> MarketPageSummary {
        guard let row = e.marketListingRow(listingID) else { return MarketPageSummary() }
        var s = MarketPageSummary(row: row, moves: e.marketBusinessMoves(listingID: listingID))
        if row.kind == .equipmentOrVehicle {
            if row.assets.first?.kind == .vehicle, let co = MarketplaceApp.shopper(e, 0), co.type == UsedCarDealer.tradeID, let lot = e.usedCarLot(companyID: co.id) {
                s.room = lot.free
                s.lotUsed = lot.used
                s.lotSpaces = lot.spaces
            }
            s.limit = e.machineBuyLimit(listingID: listingID, room: s.room)
            s.shipping = row.shippingPerUnit * Double(quantity)
            s.total = CentRounding.cents(row.unitPrice * Double(quantity) + s.shipping)
            s.deliveryDays = row.deliveryDays
            var trial = e
            if case .refused(let why) = trial.buyMachines(listingID: listingID, quantity: quantity, room: s.room) { s.refusal = why }
        } else if let quote = e.marketBuyQuote(listingID: listingID) {
            s.total = quote.total
            s.shipping = quote.shipping
            s.deliveryDays = quote.deliveryDays
            s.refusal = quote.refusal
        }
        return s
    }
}

enum MarketPurchase {
    @MainActor static func receipt(_ store: GameStore, id: String, title: String, quantity: Int, total: Double, seller: String) {
        guard let e = store.engine else { return }
        let name: String = quantity > 1 ? "\(quantity) \u{00D7} \(title)" : title
        MBReceiptCenter.shared.show(MBReceiptSummary(id: "mk." + id, app: .marketplace, brand: "Marketplace", lines: [MBReceiptLine(id: id, name: name, amount: total)], total: total,
                                                     totalCaption: "Paid to " + seller, currencyCode: e.homeCurrency.country.currencyCode,
                                                     dateText: BrandMoney.dateText(week: e.state.week, day: 0), reference: "MK-" + id, targetID: "mk-tab-sell"))
    }
}

struct MachineReceipt: Equatable {
    var lines: [MBReceiptLine]
    var now: Double
    var later: String

    static func ways(_ quote: MachineQuote?, count: Int) -> [MachinePayment] { quote == nil || count != 1 ? [.cash] : [.cash, .finance, .lease] }

    static func title(_ payment: MachinePayment) -> String {
        switch payment {
        case .cash: return "Pay now"
        case .finance: return "Finance"
        case .lease: return "Lease"
        }
    }

    static func refusal(_ quote: MachineQuote?, _ payment: MachinePayment) -> String? {
        switch payment {
        case .cash: return nil
        case .finance: return quote?.financeRefusal
        case .lease: return quote?.leaseRefusal
        }
    }

    static func make(title: String, price: Double, shipping: Double, count: Int, quote: MachineQuote?, payment: MachinePayment, money: (Double) -> String) -> MachineReceipt {
        let name: String = count > 1 ? "\(count) \u{00D7} \(title)" : title
        let delivery = MBReceiptLine(id: "delivery", name: "Delivery", amount: shipping)
        guard let quote, payment != .cash else {
            return MachineReceipt(lines: [MBReceiptLine(id: "machine", name: name, amount: price), delivery], now: price + shipping, later: "")
        }
        if payment == .finance {
            return MachineReceipt(lines: [MBReceiptLine(id: "down", name: name + ", first part", amount: quote.downPayment), delivery], now: quote.downPayment + shipping,
                                  later: "Then \(money(quote.financeMonthly)) a month for \(quote.termMonths) months. The bank can take the machine if you stop paying.")
        }
        return MachineReceipt(lines: [MBReceiptLine(id: "month", name: name + ", first month", amount: quote.leaseMonthly), delivery], now: quote.leaseMonthly + shipping,
                              later: "\(money(quote.leaseMonthly)) a month for \(quote.termMonths) months. Then you can buy it for \(money(quote.buyout)).")
    }
}

struct MarketListingPage: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbPalette) private var palette
    @ObservedObject var model: PlayerMarketModel
    let item: MarketItem
    var onClose: () -> Void
    var onBought: (Bool) -> Void

    @State private var quantity = 1
    @State private var payment: MachinePayment = .cash
    @State private var refusal: String?
    @State private var talking = false
    @State private var profile: MarketSellerPick?
    @State private var pending: PendingAction?

    private func average(_ row: MarketListingRow) -> AveragePriceRead? {
        guard let engine = store.engine, let good = row.good else { return nil }
        if row.kind == .goods { return engine.averagePrice(good: good, countryCode: row.countryCode) }
        return row.kind == .equipmentOrVehicle ? engine.averagePrice(model: good.rawValue, countryCode: row.countryCode) : nil
    }

    var body: some View {
        Group {
            switch item.source {
            case .engine(let id):
                if item.mine { MarketMineListing(item: item, listingID: id, model: model, onClose: onClose) } else { engine(id) }
            case .player(let id):
                player(id)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mk-listing")
    }

    @ViewBuilder private func engine(_ id: Int) -> some View {
        let q: Int = quantity
        let summary = store.summary("mk.page.\(id)", stamp: "\(q)") { MarketPageSummary.make($0, listingID: id, quantity: q) }
        if let summary, let row = summary.row {
            engineContent(id, row, summary)
        } else {
            MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Back", action: onClose)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func engineContent(_ id: Int, _ row: MarketListingRow, _ s: MarketPageSummary) -> some View {
        let count: Int = max(1, quantity)
        let country: String = store.engine?.marketCountryName(row.countryCode) ?? row.countryCode
        let goodsLike: Bool = row.kind == .equipmentOrVehicle || row.kind == .goods
        let cash: Double = store.engine?.state.cash ?? 0
        let receipt: MachineReceipt? = machineReceipt(row, s, count)
        let now: Double = receipt?.now ?? s.total
        let about: String = (row.kind == .equipmentOrVehicle ? TradeWords.age(row.ageYears) : TradeWords.title(of: row.kind))
            + ", from " + row.sellerName + ", " + country + "." + (goodsLike ? " " + TradeWords.arrival(days: s.deliveryDays) + "." : "")
        return MBScroll {
            hero(overlayText: item.inStock ? "In stock" : (item.stock > 1 ? "\(item.stock) available" : nil))
            if row.kind == .wholeBusiness || row.kind == .businessShare, let cid = row.businessCompanyID, let e = store.engine, let co = e.state.company(cid) {
                CompanyBanner(identity: CompanyIdentity.make(e, co, ownerName: row.sellerName)).accessibilityIdentifier("mk-business-banner")
            }
            headline(row.title, price: store.unitPrice(row.unitPrice * Double(count)), line: about)
            if let offer = store.engine?.serverListing(forLocal: id) { CompanyOfferSummary(offer: offer) }
            MBRowStack {
                fact("Usual price", .coin, detail: store.unitPrice(row.lowestPrice) + " to " + store.unitPrice(row.highestPrice),
                     value: MarketBrowse.standing(price: row.unitPrice, usual: row.referencePrice))
                fact("Market price", .chartUp, value: store.unitPrice(row.referencePrice))
                AveragePriceLine(read: average(row), money: { (v: Double) -> String in store.unitPrice(v) })
                if s.shipping > 0 && receipt == nil { fact("Shipping", .truck, value: store.unitPrice(s.shipping)) }
                if !item.inStock {
                    let life = TradeWords.listingLife(days: row.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer)
                    fact("Left", life.mark.icon, value: life.text)
                }
                fact("Your balance after", .bank, value: store.unitPrice(cash - now), tint: cash >= now ? MB.ink : MB.caution)
            }
            .padding(.vertical, -MB.Space.xs)
            .mbCard()
            .accessibilityIdentifier("mk-prices")
            .mbStagger(2)
            if s.limit > 1 || count > 1 { quantityPicker(row, s, count) }
            if let receipt { receiptCard(receipt, ways: MachineReceipt.ways(quote(row), count: count)) }
            if s.lotSpaces > 0 || s.room != nil { lotCard(s) }
            if let moves = s.moves {
                TradeMovesList(moves: moves, forBuyer: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mbCard()
            }
            if row.kind == .businessShare || row.kind == .wholeBusiness { TradeFairness(row: row) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let offer = store.engine?.serverListing(forLocal: id) {
                CompanyBidBar(listingID: offer.id).padding(.horizontal, MB.Space.page).padding(.top, MB.Space.m).background(palette.ground)
            } else {
                engineBar(id, row, s, count: count)
            }
        }
    }

    private func fact(_ title: String, _ icon: MBIcon, detail: String? = nil, value: String, tint: Color = MB.ink) -> some View {
        MBRow(title: title, subtitle: detail, leading: { MBIconWell(icon: icon) }) { Text(value).mbText(.rowFigure, color: tint) }
    }

    private func hero(overlayText: String?) -> some View {
        MarketHero(source: item.photo, fallbackIcon: MarketCard.icon(item.category), place: item.place)
            .overlay(alignment: .bottomTrailing) {
                if let overlayText { MBPhotoTag(text: overlayText).padding(MB.Space.m) }
            }
            .overlay(alignment: .topLeading) {
                if let tag = item.tag { MBPhotoTag(text: tag).padding(MB.Space.m) }
            }
    }

    private func headline(_ title: String, price: String, line: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).marketSerif(28).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(price).marketType(22, 700, item.off > 0 ? MB.loss : MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(line).marketType(13, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .mbStagger(0)
    }

    private func quantityPicker(_ row: MarketListingRow, _ s: MarketPageSummary, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.m) {
                Text("How many").mbText(.body)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: Binding(get: { Double(count) }, set: { (v: Double) in quantity = Int(v.rounded()) }), range: 1...Double(max(1, s.limit)), step: 1, label: "Quantity")
                    .accessibilityIdentifier("mk-quantity")
            }
            Text(store.unitPrice(row.unitPrice) + " each").mbText(.caption, color: MB.inkSoft)
            if let room = s.room { Text(room <= 0 ? "No room in your yard" : "Room for \(room) more").mbText(.caption, color: room <= 0 ? MB.caution : MB.inkSoft) }
            else if !item.inStock { Text("\(item.stock) listed").mbText(.caption, color: MB.inkSoft) }
        }
        .mbStagger(1)
    }

    private func lotCard(_ s: MarketPageSummary) -> some View {
        VStack(spacing: MB.Space.xs) {
            MBRow(title: "Spaces used") { Text("\(s.lotUsed) of \(s.lotSpaces)").mbText(.rowFigure) }
            MBRow(title: "Free spaces") { Text("\(max(0, s.lotSpaces - s.lotUsed))").mbText(.rowFigure, color: (s.room ?? 1) <= 0 ? MB.caution : MB.ink) }
        }
        .mbCard()
        .accessibilityIdentifier("mk-lot")
    }

    private func blockedReason(_ s: MarketPageSummary) -> String? {
        guard let room = s.room, room <= 0 else { return nil }
        return s.lotSpaces == 0 ? "These premises have no space for cars. You cannot buy this one." : "The lot is full. Sell a car before you buy this one."
    }

    private func engineBar(_ id: Int, _ row: MarketListingRow, _ s: MarketPageSummary, count: Int) -> some View {
        let way: MachinePayment = chosenPayment(row, count)
        let blocked: String? = blockedReason(s) ?? (way == .cash ? s.refusal : MachineReceipt.refusal(quote(row), way))
        return VStack(spacing: MB.Space.s) {
            if let why = refusal ?? blocked {
                Text(why).mbText(.caption, color: MB.caution).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("mk-refusal")
            }
            MBConfirmButton(title: buyTitle(row, s, count), doneTitle: "Bought", identifier: "mk-buy", awaits: true, action: { await purchase(way, id, row, s, count) })
                .disabled(blocked != nil)
                .marketBlocked(blocked, store: store)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(palette.ground)
    }

    private func buyTitle(_ row: MarketListingRow, _ s: MarketPageSummary, _ count: Int) -> String {
        let price: String = store.unitPrice(machineReceipt(row, s, count)?.now ?? s.total)
        switch chosenPayment(row, count) {
        case .finance: return "Finance it, " + price + " now"
        case .lease: return "Lease it, " + price + " now"
        case .cash: break
        }
        switch row.kind {
        case .wholeBusiness: return "Buy the business for " + price
        case .businessShare: return "Buy \(TradeWords.share(row.sharePercent ?? 0)) for " + price
        default: return count > 1 ? "Buy \(count) for " + price : "Buy for " + price
        }
    }

    @MainActor private func buy(_ id: Int, _ row: MarketListingRow, _ s: MarketPageSummary, _ count: Int) async -> Bool {
        refusal = nil
        let machine: Bool = row.kind == .equipmentOrVehicle
        let result: MarketActionResult
        if machine, case .local? = store.engine?.marketBuyRoute(listingID: id) {
            let room: Int? = s.room
            result = store.act { (e: inout GameEngine) -> MarketActionResult in e.buyMachines(listingID: id, quantity: count, room: room) } ?? .refused("Not ready.")
        } else {
            result = await PlayerMarketGateway.shared.buy(store: store, listingID: id, quantity: nil)
        }
        if case .refused(let why) = result {
            MBHaptics.play(.refuse)
            refusal = why
            return false
        }
        if machine {
            MarketPurchase.receipt(store, id: item.id, title: row.title, quantity: count, total: s.total, seller: row.sellerName)
        } else {
            MBHaptics.play(.sealThud)
            store.show(row.kind == .buildingForRent ? "Rented." : "Bought.", tone: "good")
        }
        onBought(machine)
        return true
    }

    @MainActor private func purchase(_ way: MachinePayment, _ id: Int, _ row: MarketListingRow, _ s: MarketPageSummary, _ count: Int) async -> Bool {
        if way == .cash { return await buy(id, row, s, count) }
        return buyOnTerms(row, way)
    }

    private func quote(_ row: MarketListingRow) -> MachineQuote? {
        row.kind == .equipmentOrVehicle ? store.machineQuote(listing: MarketListing(row)) : nil
    }

    private func chosenPayment(_ row: MarketListingRow, _ count: Int) -> MachinePayment {
        MachineReceipt.ways(quote(row), count: count).contains(payment) ? payment : .cash
    }

    private func machineReceipt(_ row: MarketListingRow, _ s: MarketPageSummary, _ count: Int) -> MachineReceipt? {
        guard row.kind == .equipmentOrVehicle else { return nil }
        return MachineReceipt.make(title: row.title, price: s.total - s.shipping, shipping: s.shipping, count: count, quote: quote(row),
                                   payment: chosenPayment(row, count), money: { (v: Double) -> String in store.unitPrice(v) })
    }

    private func receiptCard(_ receipt: MachineReceipt, ways: [MachinePayment]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if ways.count > 1 {
                MBSegmented(selection: $payment, items: ways, title: { (w: MachinePayment) -> String in MachineReceipt.title(w) }, label: "How to pay",
                            identifier: { (w: MachinePayment) -> String in "mk-pay-" + w.rawValue })
            }
            ForEach(receipt.lines) { (line: MBReceiptLine) in
                receiptRow(line.name, line.amount > 0 ? store.unitPrice(line.amount) : "Free", strong: false)
            }
            MBHairline()
            receiptRow("To pay now", store.unitPrice(receipt.now), strong: true)
            if !receipt.later.isEmpty {
                Text(receipt.later).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mk-receipt")
    }

    private func receiptRow(_ title: String, _ value: String, strong: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(title).mbText(strong ? .name : .body, color: strong ? MB.ink : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(strong ? .cardFigure : .rowFigure)
        }
        .accessibilityElement(children: .combine)
    }

    @MainActor private func buyOnTerms(_ row: MarketListingRow, _ payment: MachinePayment) -> Bool {
        refusal = nil
        let result: MarketActionResult = store.marketBuyMachine(listing: MarketListing(row), payment: payment)
        if case .refused(let why) = result {
            MBHaptics.play(.refuse)
            refusal = why
            return false
        }
        MBHaptics.play(.outcomeGood)
        onBought(true)
        return true
    }

    @ViewBuilder private func player(_ id: String) -> some View {
        if let l = model.listings.first(where: { (x: PlayerListing) -> Bool in x.id == id }) {
            playerContent(l)
        } else {
            MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Back", action: onClose)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func playerContent(_ l: PlayerListing) -> some View {
        let cond: Double = l.item["seen"].isNull ? l.item["cond"].double : l.item["seen"].double
        var facts: [(label: String, icon: MBIcon, value: String)] = [(label: "Condition", icon: .wrench, value: ListingFormat.condition(cond))]
        if l.item["age"].int > 0 { facts.append((label: "Age", icon: .calendar, value: "\(l.item["age"].int) years")) }
        if l.item["km"].int > 0 { facts.append((label: "Distance", icon: .truck, value: "\(l.item["km"].int.whole) km")) }
        facts.append((label: "Posted", icon: .hourglass, value: ListingFormat.posted(l.postedAt)))
        let amount: Double = store.engine.map { (e: GameEngine) -> Double in e.internalAmount(l.price, currency: l.currency) } ?? l.price
        return MBScroll {
            hero(overlayText: l.status == "sold" ? "Sold" : nil)
            headline(l.title, price: store.unitPrice(amount), line: l.kind.capitalized + ", from " + (l.mine ? "You" : l.sellerName) + ".")
            if l.status == "sold" { MBStatusPill(text: "Sold", state: .closed).mbLivePulse(model.soldAway.contains(l.id)) }
            MBRowStack {
                ForEach(Array(facts.enumerated()), id: \.offset) { (_: Int, f: (label: String, icon: MBIcon, value: String)) in
                    fact(f.label, f.icon, value: f.value)
                }
            }
            .padding(.vertical, -MB.Space.xs)
            .mbCard()
            .accessibilityIdentifier("mk-prices")
            .mbStagger(2)
            sellerCard(l).mbStagger(3)
            if let d = l.openDeal { dealNote(d).mbStagger(4) }
        }
        .accessibilityIdentifier("mk-player-listing")
        .safeAreaInset(edge: .bottom, spacing: 0) { playerBar(l) }
        .mbConfirm($pending)
        .navigationDestination(item: $profile) { (p: MarketSellerPick) in
            PlayerProfileView(playerID: p.id, knownName: p.name)
                .environment(store)
                .environment(online)
        }
        .navigationDestination(isPresented: $talking) {
            PlayerDealChat(model: model, listing: l, onClose: { talking = false })
                .environment(store)
                .environment(online)
        }
    }

    @ViewBuilder private func sellerCard(_ l: PlayerListing) -> some View {
        let seller = PlayerIdentity(id: l.sellerID, name: l.sellerName, isYou: l.mine,
                                    face: .seeded(colour: l.avatarColour ?? AvatarCatalog.colour(for: l.sellerName), seed: ArtLibrary.initials(l.sellerName), look: nil),
                                    subline: l.sellerOnline ? "Online" : ListingFormat.lastSeen(l.sellerLastSeen, online: false))
        let card = PlayerRow(identity: seller) {
            if let lv = l.sellerLevel { Text("Level \(lv)").mbText(.caption) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        if l.mine {
            card
        } else {
            Button {
                MBHaptics.play(.tick)
                profile = MarketSellerPick(id: l.sellerID, name: l.sellerName)
            } label: { card }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("mk-seller-card")
        }
    }

    private func dealNote(_ d: MarketDeal) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Your request").mbText(.name)
            Text(d.statusText).mbText(.bodyStrong)
            if d.status == "discussing", let sp = d.specialPrice {
                Text("\(d.otherName) will sell it to you for \(store.marketShort(sp, code: d.currency)).").mbText(.body)
            } else {
                Text("The money is held until \(d.otherName) answers. You get it back if the deal does not go through.").mbText(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func playerBar(_ l: PlayerListing) -> some View {
        VStack(spacing: MB.Space.s) {
            if l.mine {
                Button { askTakeDown(l) } label: { MarketBusyLabel(title: "Withdraw listing", busy: model.sending.contains(l.id)) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(model.sending.contains(l.id))
                    .accessibilityIdentifier("mk-take-down-\(l.id)")
            } else if let d = l.openDeal {
                if d.status == "discussing" {
                    MarketAcceptBar(model: model, deal: d, identifier: "mk-player-accept")
                    Button { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } } label: {
                        MarketBusyLabel(title: "No thanks", busy: model.busy)
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(model.busy)
                    .accessibilityIdentifier("mk-player-decline")
                } else {
                    Button { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } } label: {
                        MarketBusyLabel(title: "Withdraw request", busy: model.busy)
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(model.busy)
                    .accessibilityIdentifier("mk-player-withdraw")
                }
            } else {
                Button("Talk to \(l.sellerName)") {
                    MBHaptics.play(.tick)
                    talking = true
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("mk-player-talk")
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(palette.ground)
    }

    private func askTakeDown(_ l: PlayerListing) {
        pending = PendingAction(title: "Withdraw listing", message: "The item goes back to your inventory. Open requests on it are closed and the money goes back to the buyers.", button: "Withdraw") {
            Task { @MainActor in
                switch await model.cancel(l, store: store, online: online) {
                case .refused(let why):
                    MBHaptics.play(.refuse)
                    store.show(why, tone: "bad")
                case .done:
                    store.show("Withdrawn. It is back in your inventory.", tone: "n")
                    onClose()
                case .answered:
                    break
                }
            }
        }
    }

    private func run(_ success: String, _ work: @escaping () async -> MarketWrite) {
        Task { @MainActor in
            switch await work() {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                store.show(success, tone: "good")
            case .answered:
                break
            }
        }
    }
}
