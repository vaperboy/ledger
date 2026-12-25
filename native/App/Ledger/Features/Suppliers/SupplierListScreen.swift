import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierNeedRoute: Hashable, Identifiable {
    var good: String
    var id: String { good }
}

struct SupplierPage {
    var companyName: String
    var currency: Currency
    var row: SupplierGoodRow?
    var offers: [SupplierOffer]
    var places: SupplierPlacesSummary
    var line: SupplyLine?
    var byHand: Bool

    var current: SupplierContractRow? { row?.contracts.first }
    var name: String { row?.name ?? "" }
    var unit: String { row?.unitName ?? "" }
    var isService: Bool { row?.isService ?? false }
    var shown: Int { offers.first.map { SupplierListModel.shownUnits(weekly: $0.weeklyOrder, pack: $0.packUnits) } ?? 1 }
    var average: Double? { GameEngine.averageSupplierPrice(offers) }
    var currentOffer: SupplierOffer? { offers.first { $0.sellerID == current?.sellerID } }

    var standing: (title: String, detail: String) {
        SupplyWords.standing(current: currentOffer?.priceAfterGroup,
                             others: offers.filter { $0.listedPrice > 0 && (!$0.isFull || $0.sellerID == current?.sellerID) }.map(\.priceAfterGroup))
    }

    static func averageLabel(_ shown: Int, unit: String) -> String { "average for " + SupplierListModel.amountWords(shown, unit: unit) }

    func title(_ o: SupplierOffer) -> String {
        guard o.source == .government, !o.isService, let place = places.lines[o.sellerID]?.components(separatedBy: ", ").first else { return o.sellerName }
        return place
    }

    func about(_ o: SupplierOffer) -> String {
        let who: String = o.source == .government ? "Government" : o.source == .ownCompany ? "Your company" : "A player"
        let parts: [String] = places.lines[o.sellerID]?.components(separatedBy: ", ") ?? []
        let far: String? = !o.isService && parts.count > 1 ? parts.last : nil
        let days: String? = o.isService ? nil : SupplyWords.left(max(1, o.deliveryDays))
        return [who, far, days].compactMap { $0 }.joined(separator: ", ")
    }
}

struct SupplierListScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var need: SupplierNeedRoute
    @State private var opened: SupplierProfileRoute?
    @State private var picked: String?
    @State private var sort: SupplierSort = .price

    var body: some View {
        if let e = store.engine, let page = read(e) {
            let models: [SupplierRowModel] = SupplierListModel.sorted(SupplierListModel.rows(offers: page.offers, current: page.current, cur: page.currency, places: page.places.lines, metres: page.places.metres),
                                                                      by: sort, offers: page.offers)
            let chosen: String? = picked ?? models.first?.id
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    header(page)
                    MBFacts(facts: facts(page, e))
                    if models.isEmpty {
                        MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
                            .accessibilityIdentifier("suppliers-empty")
                    } else {
                        MBSegmented(selection: $sort, items: SupplierSort.offered(isService: page.isService), title: \.title, label: "Sort suppliers", identifier: { "suppliers-sort-\($0.title)" })
                        VStack(spacing: MB.Space.s) {
                            ForEach(models) { (m: SupplierRowModel) in
                                if let o = page.offers.first(where: { $0.sellerID == m.id }) {
                                    card(page, o, selected: m.id == chosen)
                                }
                            }
                        }
                        .animation(MBMotion.enter, value: sort)
                        if let o = page.offers.first(where: { $0.sellerID == chosen }) { action(page, o) }
                    }
                    NavigationLink { SupplierMoreScreen(companyID: companyID, good: need.good).modifier(CompanyColours(companyID: companyID)) } label: {
                        MBMoreLine(detail: "Your deal, imports, warehouse, feedback")
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("suppliers-more")
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("suppliers-list")
            .mbScreen(title: page.name, subtitle: "Suppliers for " + page.companyName)
            .environment(\.mbFeedbackBelow, true)
            .navigationDestination(item: $opened) { (r: SupplierProfileRoute) in SupplierProfileScreen(companyID: companyID, route: r).modifier(CompanyColours(companyID: companyID)) }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .mbScreen(title: "Suppliers")
        }
    }

    private func read(_ e: GameEngine) -> SupplierPage? {
        guard let co = e.state.company(companyID) else { return nil }
        let good = GoodID(rawValue: need.good)
        let places: SupplierPlacesSummary? = store.summary("supplierPlaces.\(companyID).\(need.good)") { (engine: GameEngine) -> SupplierPlacesSummary in
            SupplierPlacesSummary.make(engine, companyID: companyID, good: good)
        }
        let outlook: SupplyOutlook? = e.supplyOutlook(companyID: companyID)
        return SupplierPage(companyName: co.name, currency: e.currency(for: co),
                            row: e.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good },
                            offers: e.supplierOffers(companyID: companyID, good: good), places: places ?? SupplierPlacesSummary(),
                            line: outlook?.lines.first { $0.good == good }, byHand: outlook?.byHand ?? false)
    }

    private func header(_ page: SupplierPage) -> some View {
        let standing = page.standing
        var title: String = standing.title
        var detail: String = standing.detail
        if let line = page.line, line.isShort {
            title = "Runs out \(SupplyWords.when(line.runsOutInDays))."
            detail = SupplyWords.lastDay(line.orderByDays)
        }
        if page.line?.isShort != true, let late = page.currentOffer.map({ SupplyWords.late($0.history) }), late > 0, let c = page.current {
            detail = "\(c.sellerName) was late \(late == 1 ? "once" : late == 2 ? "twice" : "\(late) times") this month."
        }
        return HStack(alignment: .center, spacing: MB.Space.m) {
            SupplierGoodPicture(good: GoodID(rawValue: need.good), name: page.name, size: 72)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("suppliers-need-title")
                Text(detail).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if let weeks = page.current?.noticeWeeksLeft {
                    MBStatusPill(text: SupplierListModel.noticeLine(weeks: weeks), state: .tight)
                        .accessibilityIdentifier("suppliers-notice")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }

    private func facts(_ page: SupplierPage, _ e: GameEngine) -> [MBFact] {
        var out: [MBFact] = []
        let weekly: Int = page.line?.perWeek ?? page.offers.first?.weeklyOrder ?? page.row?.weeklyUnits ?? 0
        let covered: Bool = (page.current?.coverage ?? 0) >= 1
        out.append(MBFact(value: SupplierListModel.amountWords(weekly, unit: page.unit), label: "you use a week",
                          note: page.current == nil ? nil : covered ? "all covered" : "partly covered", noteTone: covered ? MB.gain : MB.caution))
        if let line = page.line {
            out.append(MBFact(value: SupplyWords.left(line.runsOutInDays), label: "left", note: line.isShort ? "too little" : "enough",
                              tone: line.isShort ? MB.loss : MB.inkBright, noteTone: line.isShort ? MB.loss : MB.gain))
        }
        if let average = page.average {
            let change: String? = e.goodWeeklyChange(GoodID(rawValue: need.good), companyID: companyID).map { (c: Double) -> String in
                let percent: Int = Int((c * 100).rounded())
                return percent == 0 ? "market price unchanged" : "market price \(percent > 0 ? "up" : "down") \(Figures.percentPoints(Double(abs(percent)), decimals: 0))"
            }
            out.append(MBFact(value: SupplierWords.money(average * Double(page.shown), page.currency), label: SupplierPage.averageLabel(page.shown, unit: page.unit), note: change))
        }
        if page.line == nil, let rate = page.current?.groupRate, rate > 0 {
            out.append(MBFact(value: Figures.percent(rate, decimals: 0), label: "group discount", note: "already taken off", tone: MB.gain))
        }
        return out
    }

    private func card(_ page: SupplierPage, _ o: SupplierOffer, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        let price: Double = o.priceAfterGroup * Double(page.shown)
        let versus: String? = SupplyWords.versus(price, average: page.average.map { $0 * Double(page.shown) }) { SupplierWords.money($0, page.currency) }
        let late: Bool = o.history.contains { !$0.onTime }
        let cheaper: Bool = versus?.hasSuffix("below average") == true
        let dearer: Bool = versus?.hasSuffix("above average") == true
        return Button { picked = o.sellerID } label: {
            HStack(spacing: MB.Space.m) {
                seller(page, o)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    HStack(spacing: MB.Space.xs) {
                        Text(page.title(o)).mbText(.name, color: MB.ink).lineLimit(2).minimumScaleFactor(0.8)
                        if o.sellerID == page.current?.sellerID {
                            MBStatusPill(text: "Yours", state: .ok).accessibilityIdentifier("suppliers-yours")
                        }
                        if o.isFull && o.sellerID != page.current?.sellerID { MBStatusPill(text: "Full", state: .closed) }
                    }
                    Text(page.about(o)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Text(SupplyWords.record(o.history)).mbText(.caption, color: late ? MB.loss : o.history.isEmpty ? MB.inkSoft : MB.gain)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(SupplierWords.money(price, page.currency)).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
                    Text("for " + SupplierListModel.amountWords(page.shown, unit: page.unit)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    if let versus {
                        Text(versus).mbText(.micro, color: cheaper ? MB.gain : dearer ? MB.loss : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .layoutPriority(1)
            }
            .padding(MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(shape)
            .background(shape.fill(selected ? MB.cardHair.opacity(0.35) : Color.clear))
            .overlay(shape.strokeBorder(selected ? MB.brass : Color.clear, lineWidth: 2))
        }
        .buttonStyle(MBPressStyle())
        .opacity(o.isFull && o.sellerID != page.current?.sellerID ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("supplier-row-\(o.sellerID)")
    }

    @ViewBuilder private func seller(_ page: SupplierPage, _ o: SupplierOffer) -> some View {
        if o.source == .government {
            MBArt(.file("prop.harbourwarehouse"), contentMode: .fit).frame(width: 56, height: 48)
        } else if let e = store.engine, let id = o.companyID, let co = e.state.company(id) {
            CompanyCrest(art: TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: co.type), mark: e.businessMark(co), size: .s44, label: o.sellerName)
        } else {
            SupplierGoodPicture(good: GoodID(rawValue: need.good), name: page.name)
        }
    }

    private func action(_ page: SupplierPage, _ o: SupplierOffer) -> some View {
        let isCurrent: Bool = o.sellerID == page.current?.sellerID
        let good = GoodID(rawValue: need.good)
        let line: SupplyLine? = page.line
        return VStack(spacing: MB.Space.s) {
            if !isCurrent {
                Button { sign(o) } label: { Text(o.isFull ? "\(page.title(o)) is full" : "Buy from \(page.title(o))").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(o.isFull)
                    .accessibilityIdentifier("supplier-sign")
            } else if page.byHand, let line, line.onTheWay == 0 || line.isShort {
                let id: Int = companyID
                let read: SupplyCostSummary? = store.summary("supplyCost.\(id).\(need.good)") { (e: GameEngine) -> SupplyCostSummary in SupplyCostSummary(cost: e.supplyOrderCost(companyID: id, good: good)) }
                Button { order(good) } label: {
                    Text("Order \(SupplierListModel.amountWords(line.orderUnits, unit: page.unit)) now, \(SupplierWords.money(read?.cost ?? 0, page.currency))").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("supplier-order")
            }
            Text(caption(page, o, isCurrent: isCurrent)).mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { opened = SupplierProfileRoute(good: need.good, sellerID: o.sellerID) } label: { Text("See the seller").underline() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("suppliers-see-seller")
        }
        .frame(maxWidth: .infinity)
    }

    private func caption(_ page: SupplierPage, _ o: SupplierOffer, isCurrent: Bool) -> String {
        if isCurrent {
            if let line = page.line, page.byHand, line.onTheWay > 0 { return "On the way, \(SupplyWords.arrives(line.arrivesInDays ?? 1))." }
            if page.isService { return "You pay \(page.title(o)) as you use the hours." }
            return page.byHand ? "From \(page.title(o)), your seller." : "Your manager orders from \(page.title(o))."
        }
        if let now = page.currentOffer?.priceAfterGroup, now > o.priceAfterGroup {
            return "\(SupplierWords.money((now - o.priceAfterGroup) * Double(page.shown), page.currency)) less for every \(SupplierListModel.amountWords(page.shown, unit: page.unit))."
        }
        return "A deal costs nothing to sign."
    }

    private func order(_ good: GoodID) {
        let id: Int = companyID
        let result: SupplyOrderResult? = store.act { (e: inout GameEngine) -> SupplyOrderResult in e.orderSupply(companyID: id, good: good) }
        if let result { store.show(SupplyWords.ordered(result), tone: result.orders > 0 ? "good" : "warn") }
    }

    private func sign(_ o: SupplierOffer) {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let seller: String = o.sellerID
        let result: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in e.supplierChoose(companyID: id, good: good, sellerID: seller) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("\(o.sellerName) is now your supplier.", tone: "good") }
    }
}
