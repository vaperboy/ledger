import Countries
import SwiftUI
import GameCore
import PlayerMarket
import Simulation
import Businesses

struct TradeEditorSpec: Equatable {
    var title: String
    var detail: String
    var band: MarketReferenceBand
    var maxQuantity: Int
    var unitName: String
    var isRent: Bool
    var isBusiness: Bool
    var block: String?
    var loanNote: String?
    var sharePercent: Int = 100
    var shareCeiling: Int = 0
    var businessID: Int = 0
    var paidTo: String? = nil
}

struct TradeListingEditor: View {
    let target: TradeSellTarget
    var listed: () -> Void
    var heading = true
    var startShare: Int? = nil
    @Environment(GameStore.self) var store
    @Environment(\.popupClose) var popupClose
    @Environment(\.dynamicTypeSize) var type
    @State var price: Double?
    @State private var quantity: Double?
    @State private var sharePercentValue: Double?
    @State var term = 12
    @State var refusal: String?
    @State var sending = false
    @State var market: Double?
    @State private var details = false

    var body: some View {
        let summary = store.summary("trade.sell") { TradeSellSummary.make($0) }
        if let summary, let spec = spec(summary) {
            if let ref = dealtPlace {
                placeDeal(spec, ref: ref)
            } else {
                form(spec)
            }
        } else if dealtPlace != nil {
            placeGone
        } else {
            MBEmptyState.nothingFound(title: "That is no longer yours to sell.", actionTitle: "Close", action: { popupClose?() })
        }
    }

    private var average: AveragePriceRead? {
        guard let engine = store.engine else { return nil }
        switch target {
        case .good(let id):
            let good: MarketSellableGood? = store.summary("trade.sell") { TradeSellSummary.make($0) }?.goods.first { $0.id == id }
            return good.flatMap { engine.averagePrice(good: $0.good, countryCode: $0.countryCode) }
        case .machine(let ref):
            return engine.averagePrice(asset: ref)
        case .property, .place, .business:
            return nil
        }
    }

    var photo: ArtSource? {
        guard let e = store.engine, let summary = store.summary("trade.sell", { TradeSellSummary.make($0) }) else { return nil }
        return MarketPictures.sell(target, summary, e)
    }

    private func spec(_ s: TradeSellSummary) -> TradeEditorSpec? {
        switch target {
        case .good(let id):
            return s.goods.first { $0.id == id }.map {
                TradeEditorSpec(title: $0.name, detail: "\(TradeWords.quantity($0.quantity, unit: $0.unitName)) in stock in \(store.engine?.marketCountryName($0.countryCode) ?? $0.countryCode)", band: $0.band,
                                maxQuantity: $0.quantity, unitName: $0.unitName, isRent: false, isBusiness: false, block: $0.block, loanNote: nil)
            }
        case .machine(let ref):
            return s.machines.first { $0.ref == ref }.flatMap { machine in
                machine.band.map { TradeEditorSpec(title: machine.name, detail: TradeWords.age(machine.ageYears), band: $0, maxQuantity: 1, unitName: "", isRent: false, isBusiness: false, block: machine.block, loanNote: nil) }
            }
        case .property(let ref):
            return s.properties.first { $0.ref == ref }.map { property in
                TradeEditorSpec(title: property.title, detail: property.usage, band: property.saleBand, maxQuantity: 1, unitName: "", isRent: false, isBusiness: false, block: property.saleBlock, loanNote: nil)
            }
        case .place(let ref):
            return s.places.first { $0.ref == ref }.map { place in
                TradeEditorSpec(title: place.title, detail: place.usage, band: place.rentBand, maxQuantity: 1, unitName: "", isRent: true, isBusiness: false, block: place.block, loanNote: nil, paidTo: place.paidTo)
            }
        case .business(let id):
            return s.businesses.first { $0.companyID == id }.map { (business: MarketSellableBusiness) -> TradeEditorSpec in
                let ceiling: Int = business.percentCeiling
                let percent: Int = min(max(Int(sharePercentValue ?? Double(startShare ?? ceiling)), 1), ceiling)
                guard percent < 100 else {
                    return TradeEditorSpec(title: business.name, detail: "\(Figures.counted(business.buildingCount, "building", "buildings")), \(Figures.counted(business.machineCount, "machine", "machines")), \(business.staffCount) staff", band: business.band, maxQuantity: 1, unitName: "", isRent: false, isBusiness: true,
                                           block: business.block, loanNote: business.loanCount > 0 ? "Loans of \(store.unitPrice(business.loanBalance)) go to the buyer." : nil,
                                           sharePercent: 100, shareCeiling: business.largestShare >= 1 ? ceiling : 0, businessID: id)
                }
                let band: MarketReferenceBand = store.engine?.businessShareBand(companyID: id, percent: percent) ?? business.band
                let block: String? = store.engine?.businessShareBlock(companyID: id, percent: percent)
                return TradeEditorSpec(title: "\(TradeWords.share(percent)) of \(business.name)", detail: "You sell part of the business and keep the rest. The buyer joins its owners and shares in its profit.", band: band, maxQuantity: 1, unitName: "",
                                       isRent: false, isBusiness: false, block: block, loanNote: nil, sharePercent: percent, shareCeiling: ceiling, businessID: id)
            }
        }
    }

    func bounds(_ spec: TradeEditorSpec) -> ClosedRange<Double> {
        var lowest: Double = spec.band.lowestPrice
        var highest: Double = spec.band.highestPrice
        if case .business(let id) = target, let worth = store.engine?.companyWorth(companyID: id), worth.value > 0 {
            let value: Double = worth.value * Double(spec.sharePercent) / 100
            lowest = max(lowest, value * ServerBusinessListing.lowestShare)
            highest = min(highest, value * ServerBusinessListing.highestShare)
        }
        let low: Double = (lowest * 100).rounded(.up) / 100
        let high: Double = max(low, (highest * 100).rounded(.down) / 100)
        return low...high
    }

    private func form(_ spec: TradeEditorSpec) -> some View {
        let range: ClosedRange<Double> = bounds(spec)
        let each: Double = min(max(price ?? spec.band.referencePrice, range.lowerBound), range.upperBound)
        let count: Int = spec.maxQuantity > 1 ? min(Int(quantity ?? Double(spec.maxQuantity)), spec.maxQuantity) : 1
        let total: Double = (each * Double(count) * 100).rounded() / 100
        let fee: Double = spec.isRent ? 0 : (store.engine?.marketSaleFee(on: total) ?? 0)
        let unreached: Bool = refusal == CityWords.unreachable
        let reason: String? = unreached ? nil : refusal
        let blocked: Bool = spec.block != nil && !unreached
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            if unreached { MBEmptyState.error(title: CityWords.unreachable, retry: { refusal = nil; submit(spec, each: each, count: count) }) }
            if heading { head(spec) }
            if case .business = target, spec.shareCeiling >= 100 { shareTabs(spec) }
            if blocked {
                MarketPageTitle(title: "You cannot sell it now")
                Text(spec.block ?? "").marketType(14, 600, MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("trade-why-not")
                if isBusiness, spec.shareCeiling > 1 { sharePicker(spec) }
            } else {
                if spec.shareCeiling > 1 && spec.sharePercent < 100 {
                    MarketPageTitle(title: "You sell \(TradeWords.share(spec.sharePercent)) and keep \(TradeWords.share(100 - spec.sharePercent))", line: "The buyer shares in the profit.")
                    sharePicker(spec)
                    Text("Your price for the " + TradeWords.share(spec.sharePercent)).marketType(14, 700).frame(maxWidth: .infinity)
                } else {
                    MarketPageTitle(title: asking(spec), line: isBusiness ? "The buyer gets all of it, with the staff." : "")
                    if spec.shareCeiling > 1 && spec.shareCeiling < 100 { sharePicker(spec) }
                }
                priceControls(spec, each: each, range: range)
                if !hasMarketStrip { AveragePriceLine(read: average, money: { (v: Double) -> String in store.unitPrice(v) }) }
                if spec.maxQuantity > 1 { quantityPicker(spec, count: count) }
                if let note = spec.loanNote { Text(note).marketType(14, 600, MB.caution).fixedSize(horizontal: false, vertical: true) }
                if isBusiness || spec.sharePercent < 100 {
                    if onSalePage {
                        saleSafety
                        saleFacts(total: total, fee: fee, tax: gainsTax(spec, total: total))
                    }
                    businessFigures(spec: spec, each: each, total: total, fee: fee)
                } else {
                    figures(spec: spec, each: each, count: count, total: total, fee: fee)
                    listingLength(spec)
                }
                if let reason { Text(reason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("trade-why-not") }
            }
        }
        .mbSheetFooter(when: !blocked) {
            Button(sending ? "Listing..." : listTitle(spec, total: total)) { submit(spec, each: each, count: count) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(sending)
                .accessibilityIdentifier("trade-list")
            useInCompany
        }
    }

    @ViewBuilder private func head(_ spec: TradeEditorSpec) -> some View {
        if case .business(let id) = target, let e = store.engine, let company = e.state.company(id) {
            CompanyBanner(identity: CompanyIdentity.make(e, company, ownerName: ""))
        } else {
            MarketThingHead(source: photo, icon: .cart, title: spec.title, lines: [spec.detail])
        }
    }

    private func asking(_ spec: TradeEditorSpec) -> String {
        let price: String = store.unitPrice(spec.band.referencePrice)
        if case .business(let id) = target { return (store.engine?.state.company(id)?.name ?? "It") + " is worth " + price }
        if case .good = target { return "Others sell it for " + price + (spec.unitName.isEmpty ? " each" : " a " + spec.unitName) }
        return "Others sell it for " + price
    }

    private func listTitle(_ spec: TradeEditorSpec, total: Double) -> String {
        if onSalePage { return "Put it up for sale" }
        if spec.isRent { return "List for \(store.unitPrice(total)) a month" }
        if spec.sharePercent < 100 { return "List \(TradeWords.share(spec.sharePercent)) for \(store.unitPrice(total))" }
        return "List for \(store.unitPrice(total))"
    }

    func priceControls(_ spec: TradeEditorSpec, each: Double, range: ClosedRange<Double>) -> some View {
        let fair: Double = spec.band.referencePrice
        let market: Double = min(max(fair, range.lowerBound), range.upperBound)
        let code: String = store.engine?.homeCurrencyCode ?? ""
        let step: Double = max(0.01, (fair * 0.01).rounded())
        func clamp(_ v: Double) -> Double { min(max((v * 100).rounded() / 100, range.lowerBound), range.upperBound) }
        return VStack(spacing: MB.Space.s) {
            MarketPriceStepper(text: store.unitPrice(each), typed: String(Int(saturating: (store.engine?.serverAmount(each, currency: code) ?? each).rounded())),
                               lower: { price = clamp(each - step) }, raise: { price = clamp(each + step) },
                               enter: { (v: Double) in price = clamp(store.engine?.internalAmount(v, currency: code) ?? v) })
            MarketAskRange(value: each, range: range, market: market, money: { (v: Double) -> String in store.unitPrice(v) },
                        lowWord: spec.isRent ? "rents fast" : "sells fast", highWord: spec.isRent ? "the top price" : "waits long",
                        label: spec.isRent ? "Monthly rent" : "Asking price", set: { (v: Double) in price = clamp(v) })
        }
    }

    private func quantityPicker(_ spec: TradeEditorSpec, count: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Selling \(TradeWords.quantity(count, unit: spec.unitName)) of \(TradeWords.quantity(spec.maxQuantity, unit: spec.unitName))").marketType(14, 700)
            MBSlider(value: Binding(get: { Double(count) }, set: { (v: Double) in quantity = v.rounded() }), range: 1...Double(spec.maxQuantity), step: 1, marks: [], label: "Quantity to sell")
                .accessibilityIdentifier("trade-sell-quantity")
            HStack {
                Text(TradeWords.quantity(1, unit: spec.unitName)).marketType(13, 700)
                Spacer(minLength: MB.Space.s)
                Text(TradeWords.quantity(spec.maxQuantity, unit: spec.unitName)).marketType(13, 700)
            }
        }
    }

    @ViewBuilder private var useInCompany: some View {
        if case .machine(let ref) = target, let machine = store.summary("trade.sell", { TradeSellSummary.make($0) })?.machines.first(where: { $0.ref == ref }), machine.state == .idle {
            ForEach(machine.attachTargets) { (t: MarketAttachTarget) in
                Button("Or use it in " + t.name) {
                    refusal = store.tradeAct("Put to work.", { (e: inout GameEngine) -> MarketActionResult in e.attachToBusiness(ref, companyID: t.id) }, then: { (_: MarketActionResult) in popupClose?() })
                }
                .buttonStyle(MBQuietButtonStyle())
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("trade-machine-attach-\(machine.id)-\(t.id)")
            }
        }
    }

    private var isBusiness: Bool {
        if case .business = target { return true }
        return false
    }

    private var onSalePage: Bool { isBusiness && !heading }

    private var saleSafety: some View {
        MBRowStack {
            MBRow(title: "Your team is safe", subtitle: "They keep their jobs for 90 days in the buyer's game", leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
            MBRow(title: "Money is held safely", subtitle: "Held from the buyer's bid until you sign or refuse", leading: { MBIconView(.lock, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
        }
    }

    private func saleFacts(total: Double, fee: Double, tax: Double) -> some View {
        var loan: Double = 0
        if case .business(let id) = target {
            loan = store.summary("trade.sell") { TradeSellSummary.make($0) }?.businesses.first { $0.companyID == id }?.loanBalance ?? 0
        }
        var facts: [MBPageFact] = [MBPageFact(value: store.unitPrice(fee), label: "fee")]
        if loan > 0 { facts.append(MBPageFact(value: store.unitPrice(loan), label: "loan goes along")) }
        if tax > 0 { facts.append(MBPageFact(value: store.unitPrice(tax), label: "capital gains tax")) }
        facts.append(MBPageFact(value: store.unitPrice(total - fee - tax), label: "you get"))
        return MBFactRow(facts: facts).mbCard()
    }

    private var hasMarketStrip: Bool {
        switch target {
        case .property, .place, .business: return true
        case .good, .machine: return false
        }
    }

    @ViewBuilder func marketStrip(_ spec: TradeEditorSpec, each: Double) -> some View {
        let what: String = spec.isRent ? "Your rent" : "Your price"
        let summary: TradeSellSummary? = store.summary("trade.sell") { TradeSellSummary.make($0) }
        switch target {
        case .business(let id):
            if let company = store.engine?.state.company(id), let worth = store.engine?.companyWorth(companyID: id) {
                CompanyMarketStrip(tradeID: company.type, countryCode: company.countryCode, value: worth.value * Double(spec.sharePercent) / 100,
                                   yours: each, yoursWhat: what, found: $market)
            }
        case .property(let ref):
            if let spot = store.cityKey(of: ref) {
                PlaceMarketStrip(placeID: spot.placeID, countryCode: spot.key.countryCode, rent: false, land: ref.kind == .plot, yours: each, yoursWhat: what, found: $market)
            } else if let property = summary?.properties.first(where: { $0.ref == ref }) {
                PropertyMarketStrip(kind: property.isPlot ? .plot : .buildingForSale, countryCode: property.countryCode, value: spec.band.referencePrice,
                                    yours: each, yoursWhat: what, found: $market)
            }
        case .place(let ref):
            if let spot = store.cityKey(of: ref) {
                PlaceMarketStrip(placeID: spot.placeID, countryCode: spot.key.countryCode, rent: true, land: ref.kind == .plot, yours: each, yoursWhat: what, found: $market)
            } else if let place = summary?.places.first(where: { $0.ref == ref }) {
                PropertyMarketStrip(kind: .buildingForRent, countryCode: place.countryCode, value: spec.band.referencePrice, yours: each, yoursWhat: what, found: $market)
            }
        case .good, .machine:
            EmptyView()
        }
    }

    private func shareTabs(_ spec: TradeEditorSpec) -> some View {
        MBSegmented(selection: Binding(get: { spec.sharePercent >= 100 }, set: { (whole: Bool) in sharePercentValue = whole ? 100 : 30; price = nil }),
                    items: [true, false], title: { (whole: Bool) -> String in whole ? "Whole business" : "A part of it" }, label: "How much to sell",
                    identifier: { (whole: Bool) -> String in whole ? "trade-share-whole" : "trade-share-part" })
    }

    private func sharePicker(_ spec: TradeEditorSpec) -> some View {
        let most: Int = min(spec.shareCeiling, 99)
        return VStack(spacing: MB.Space.xxs) {
            MBSlider(value: Binding(get: { Double(min(spec.sharePercent, most)) }, set: { (v: Double) in sharePercentValue = v.rounded(); price = nil }), range: 1...Double(max(2, most)), step: 1, marks: [], label: "Share to sell")
                .accessibilityIdentifier("trade-share-percent")
            HStack(alignment: .top) {
                Text(TradeWords.share(1)).marketType(13, 700)
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(TradeWords.share(max(2, most))).marketType(13, 700)
                    Text("you always keep 1%").marketType(12, 400, MB.inkSoft)
                }
            }
        }
    }

    private func figures(spec: TradeEditorSpec, each: Double, count: Int, total: Double, fee: Double) -> some View {
        MarketLines {
            if spec.maxQuantity > 1 { MarketLine(label: spec.unitName.isEmpty ? "Price each" : "Price each " + spec.unitName, value: store.unitPrice(each)) }
            MarketLine(label: "The buyer pays", value: store.unitPrice(total))
            MarketLine(label: "Sales fee, \(Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0))", value: "\u{2212}" + store.unitPrice(fee))
            MarketLine(label: "You get", value: store.unitPrice(total - fee), tint: MB.gain, strong: true)
        }
    }

    @ViewBuilder private func businessFigures(spec: TradeEditorSpec, each: Double, total: Double, fee: Double) -> some View {
        let tax: Double = gainsTax(spec, total: total)
        MarketLines {
            if !onSalePage { MarketLine(label: "You get after fee and tax", value: store.unitPrice(total - fee - tax), tint: MB.gain, strong: true) }
            Button {
                MBHaptics.play(.select)
                withAnimation(MBMotion.enter) { details.toggle() }
            } label: {
                MBRow(title: "Details") {
                    HStack(spacing: MB.Space.xs) {
                        Text("Fee, tax, profit").mbText(.rowFigure)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint).rotationEffect(.degrees(details ? 90 : 0))
                    }
                }
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("trade-details")
        }
        if details {
            MarketLines {
                MarketLine(label: "The buyer pays", value: store.unitPrice(total))
                MarketLine(label: "Sales fee, \(Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0))", value: "\u{2212}" + store.unitPrice(fee))
                if tax > 0 { MarketLine(label: "Tax on what you earned", value: "\u{2212}" + store.unitPrice(tax)) }
            }
            if let moves = businessMoves(spec) { TradeMovesList(moves: moves, forBuyer: false) }
            if case .business(let id) = target, let engine = store.engine, let company = engine.state.company(id) {
                let profit: Double = Valuation.tradingProfit(company, week: engine.state.week)
                VStack(alignment: .leading, spacing: 0) {
                    Text("What buyers look at first").marketType(13, 700, MB.inkSoft)
                    MarketLine(label: "Profit, last 12 months", value: profit == 0 ? "Too new" : store.unitPrice(profit))
                        .accessibilityIdentifier("trade-profit")
                }
            }
            marketStrip(spec, each: each)
            listingLength(spec)
        }
    }

    @ViewBuilder private func listingLength(_ spec: TradeEditorSpec) -> some View {
        let days: Int = store.engine?.marketListingDays ?? 28
        let after: String = spec.isRent ? "Change or withdraw it \(store.appOpen(.airStay) ? "in AirStay" : "from the Map")." : "Renew it or withdraw it from My listings."
        if case .machine = target {
            GameDaysLabel("The listing stays up for \(GameDaysWords.count(days)). " + after)
        } else {
            RealTimeLabel("The listing stays up for \(RealTimeWords.days(days)). " + after)
        }
    }

    func gainsTax(_ spec: TradeEditorSpec, total: Double) -> Double {
        guard case .business(let id) = target else { return 0 }
        let percent: Int? = spec.sharePercent < 100 ? spec.sharePercent : nil
        return store.engine?.businessSaleQuote(companyID: id, percent: percent, price: total)?.capitalGainsTax ?? 0
    }

    private func businessMoves(_ spec: TradeEditorSpec) -> MarketBusinessMoves? {
        guard spec.isBusiness, case .business(let id) = target else { return nil }
        return store.engine?.marketSellMoves(companyID: id)
    }

    func submit(_ spec: TradeEditorSpec, each: Double, count: Int) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            await Task.yield()
            await perform(spec, each: each, count: count)
            sending = false
        }
    }

    private func perform(_ spec: TradeEditorSpec, each: Double, count: Int) async {
        let chosen: TradeSellTarget = target
        let months: Int = term
        let sellable: MarketSellableGood? = {
            if case .good(let id) = chosen { return store.summary("trade.sell") { TradeSellSummary.make($0) }?.goods.first { $0.id == id } }
            return nil
        }()
        if case .good = chosen {
            guard let sellable else { store.show("That is gone.", tone: "warn"); return }
            refusal = await store.tradeActOnline("Listed.", { await PlayerMarketGateway.shared.listGoods(store: store, good: sellable.good, quantity: count, unitPrice: each, countryCode: sellable.countryCode) }, then: { (_: MarketActionResult) in
                popupClose?()
                listed()
            })
            return
        }
        if case .business(let id) = chosen {
            let percent: Int = spec.sharePercent
            refusal = await store.tradeActOnline("Listed.", { await PlayerMarketGateway.shared.listBusiness(store: store, companyID: id, percent: percent, price: each) }, then: { (_: MarketActionResult) in
                popupClose?()
                listed()
            })
            return
        }
        if case .property(let ref) = chosen, await store.citySellsDirectly(ref) {
            refusal = await store.cityAsk(ref, price: Int(each.rounded()))
            if refusal == nil {
                store.show("Listed.", tone: "n")
                popupClose?()
                listed()
            }
            return
        }
        if case .property(let ref) = chosen {
            refusal = await store.tradeActOnline("Listed.", { await PlayerMarketGateway.shared.listPlace(store: store, ref: ref, price: each) }, then: { (_: MarketActionResult) in
                popupClose?()
                listed()
            })
            return
        }
        if case .place(let ref) = chosen, await !store.cityReachable(for: ref) {
            refusal = CityWords.unreachable
            return
        }
        refusal = store.tradeAct("Listed.", { (e: inout GameEngine) -> MarketActionResult in
            switch chosen {
            case .good: return .refused("That is gone.")
            case .machine(let ref): return e.listMachineForSale(asset: ref, unitPrice: each)
            case .place(let ref): return e.letPlace(building: ref, monthlyRent: each, termMonths: months)
            case .property: return .refused("That is gone.")
            case .business(let id): return spec.sharePercent < 100 ? e.listBusinessShare(companyID: id, percent: spec.sharePercent, price: each) : e.listBusinessForSale(companyID: id, price: each)
            }
        }, then: { (_: MarketActionResult) in
            popupClose?()
            listed()
        })
    }
}
