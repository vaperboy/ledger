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
        let reason: String? = unreached ? spec.block : refusal ?? spec.block
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            if unreached { MBEmptyState.error(title: CityWords.unreachable, retry: { refusal = nil; submit(spec, each: each, count: count) }) }
            if heading {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Color.clear
                        .frame(height: 140)
                        .overlay { GeometryReader { (geo: GeometryProxy) in BrandPhoto(source: photo, size: geo.size, icon: .cart) } }
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        .accessibilityHidden(true)
                    Text(spec.title).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                    Text(spec.detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if hasMarketStrip {
                    marketStrip(spec, each: each)
                    askedRow(spec, each: each)
                } else {
                    AveragePriceLine(read: average, money: { (v: Double) -> String in store.unitPrice(v) })
                }
                Text("Market price \(store.unitPrice(spec.band.referencePrice)). You can ask \(store.unitPrice(range.lowerBound)) to \(store.unitPrice(range.upperBound)).").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                MBSlider(value: Binding(get: { each }, set: { (v: Double) in price = min(max((v * 100).rounded() / 100, range.lowerBound), range.upperBound) }), range: range,
                         step: max(0.01, (range.upperBound - range.lowerBound) / 200),
                         marks: [MBSliderMark(value: min(max(spec.band.referencePrice, range.lowerBound), range.upperBound), label: "Market")], label: spec.isRent ? "Monthly rent" : "Asking price")
                    .accessibilityIdentifier("trade-price")
                HStack {
                    Text(isBusiness ? "Sells fast" : store.unitPrice(range.lowerBound)).mbText(.micro, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(isBusiness ? "Waits long" : store.unitPrice(range.upperBound)).mbText(.micro, color: MB.inkSoft)
                }
                HStack(spacing: MB.Space.s) {
                    MBChip(title: "Market price", isSelected: abs(each - spec.band.referencePrice) < 0.005) { price = min(max(spec.band.referencePrice, range.lowerBound), range.upperBound) }
                        .accessibilityIdentifier("trade-price-market")
                }
            }
            if spec.maxQuantity > 1 {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Selling \(TradeWords.quantity(count, unit: spec.unitName)) of \(spec.maxQuantity)").mbText(.name)
                    MBSlider(value: Binding(get: { Double(count) }, set: { (v: Double) in quantity = v.rounded() }), range: 1...Double(spec.maxQuantity), step: 1, marks: [], label: "Quantity to sell")
                        .accessibilityIdentifier("trade-sell-quantity")
                }
            }
            if spec.shareCeiling > 1 { sharePicker(spec) }
            if case .business(let id) = target, let engine = store.engine, let company = engine.state.company(id) {
                let profit: Double = Valuation.tradingProfit(company, week: engine.state.week)
                MBRow(title: "Profit, last 12 months", subtitle: "What buyers look at first",
                      leading: { MBIconView(.chartUp, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(profit == 0 ? "Too new" : store.unitPrice(profit)).mbText(.rowFigure) })
                    .accessibilityIdentifier("trade-profit")
            }
            if let moves = businessMoves(spec) { TradeMovesList(moves: moves, forBuyer: false) }
            if let note = spec.loanNote { Text(note).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            if onSalePage {
                saleSafety
                saleFacts(total: total, fee: fee, tax: gainsTax(spec, total: total))
            } else {
                figures(spec: spec, each: each, count: count, total: total, fee: fee)
            }
            if let reason { Text(reason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("trade-why-not") }
        }
        .mbSheetFooter {
            if !type.isAccessibilitySize { listingLength(spec) }
            Button(sending ? "Listing..." : (onSalePage ? "Put it up for sale" : spec.isRent ? "List for \(store.unitPrice(each)) a month" : "List for \(store.unitPrice(total))")) { submit(spec, each: each, count: count) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(spec.block != nil || sending)
                .accessibilityIdentifier("trade-list")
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

    private func askedRow(_ spec: TradeEditorSpec, each: Double) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(spec.isRent ? "Your rent" : "Your asking price").mbText(.name)
                Spacer(minLength: MB.Space.s)
                if let market, market > 0 {
                    let percent: Int = Int(((each / market - 1) * 100).rounded())
                    let against: String = spec.isRent ? "average" : "market"
                    Text(percent == 0 ? "At " + against : [Figures.percentPoints(Double(abs(percent)), decimals: 0), percent > 0 ? "above" : "below", against].joined(separator: " ")).mbText(.caption, color: MB.inkSoft)
                }
            }
            Text(store.unitPrice(each)).mbText(.screenTitle).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    private func sharePicker(_ spec: TradeEditorSpec) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(spec.sharePercent >= 100 ? "Selling the whole business" : "Share to sell: \(TradeWords.share(spec.sharePercent))").mbText(.name)
            MBSlider(value: Binding(get: { Double(spec.sharePercent) }, set: { (v: Double) in sharePercentValue = v.rounded(); price = nil }), range: 1...Double(spec.shareCeiling), step: 1, marks: [], label: "Share to sell")
                .accessibilityIdentifier("trade-share-percent")
            if spec.shareCeiling >= 100 {
                MBChip(title: "Whole business", isSelected: spec.sharePercent >= 100) { sharePercentValue = 100; price = nil }
                    .accessibilityIdentifier("trade-share-whole")
            }
            Text("You must keep at least 1% of it.").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func figures(spec: TradeEditorSpec, each: Double, count: Int, total: Double, fee: Double) -> some View {
        let tax: Double = gainsTax(spec, total: total)
        return VStack(spacing: MB.Space.s) {
            if spec.maxQuantity > 1 { TradeFigure(label: "Price each", value: store.unitPrice(each)) }
            TradeFigure(label: spec.isRent ? "Rent a month" : "Buyer pays", value: store.unitPrice(total))
            if spec.isRent {
                TradeFigure(label: "Fee", value: "None on rent")
            } else {
                TradeFigure(label: "Sales fee \(Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0))", value: "\u{2212}" + store.unitPrice(fee))
            }
            if tax > 0 { TradeFigure(label: "Capital gains tax", value: "\u{2212}" + store.unitPrice(tax)) }
            TradeFigure(label: spec.paidTo != nil ? "The company gets each month" : (spec.isRent ? "You get each month" : "You get"), value: store.unitPrice(total - fee - tax), tint: MB.gain)
            if type.isAccessibilitySize { listingLength(spec) }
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
