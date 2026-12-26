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
        SupplyWords.standing(current: currentOffer?.listedPrice,
                             others: offers.filter { $0.listedPrice > 0 && (!$0.isFull || $0.sellerID == current?.sellerID) }.map(\.listedPrice))
    }

    static let harbourPictures: [String] = ["prop.harbourwarehouse", "backdrop.backdrop.harbour", "collection.harbour", "backdrop.gold.backdrop.harbourdusk", "backdrop.gold.coll.harbour"]

    static func harbourArt(_ sellerID: String, among sellers: [String]) -> String {
        let index: Int = sellers.sorted().firstIndex(of: sellerID) ?? 0
        return harbourPictures[index % harbourPictures.count]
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
    @State private var sort: SupplierSort = .price

    var body: some View {
        if let e = store.engine, let page = read(e) {
            let models: [SupplierRowModel] = SupplierListModel.sorted(SupplierListModel.rows(offers: page.offers, current: page.current, cur: page.currency, places: page.places.lines, metres: page.places.metres),
                                                                      by: sort, offers: page.offers)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    header(page, e)
                    due(page)
                    if models.isEmpty {
                        MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
                            .accessibilityIdentifier("suppliers-empty")
                    } else {
                        MBSegmented(selection: $sort, items: SupplierSort.offered(isService: page.isService), title: \.title, label: "Sort suppliers", identifier: { "suppliers-sort-\($0.title)" })
                        VStack(spacing: 0) {
                            ForEach(models) { (m: SupplierRowModel) in
                                if let o = page.offers.first(where: { $0.sellerID == m.id }) {
                                    line(page, o)
                                    if m.id != models.last?.id { MBHairline() }
                                }
                            }
                        }
                        .animation(MBMotion.enter, value: sort)
                    }
                    action(page)
                    MBRowStack {
                        own(page)
                        MBFeedbackRow(place: page.name)
                    }
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("suppliers-list")
            .mbScreen(title: page.name, subtitle: page.companyName)
            .environment(\.mbFeedbackBelow, true)
            .task { await PlayerMarketGateway.shared.syncPrices(store: store) }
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

    private func header(_ page: SupplierPage, _ e: GameEngine) -> some View {
        let change: String? = e.goodWeeklyChange(GoodID(rawValue: need.good), companyID: companyID).map { (c: Double) -> String in
            let percent: Int = Int((c * 100).rounded())
            return percent == 0 ? "same as last week" : "\(percent > 0 ? "up" : "down") \(Figures.percentPoints(Double(abs(percent)), decimals: 0)) this week"
        }
        let weekly: Int = page.line?.perWeek ?? page.offers.first?.weeklyOrder ?? page.row?.weeklyUnits ?? 0
        let use: String = "You use \(SupplierListModel.amountWords(weekly, unit: page.unit)) a week."
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            if let average = page.average {
                Text("Price now, " + SupplierPage.averageLabel(page.shown, unit: page.unit)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(SupplierWords.money(average * Double(page.shown), page.currency)).mbText(.bigFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.6)
                    if let change { Text(change).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                }
            }
            Text(page.standing.title + " " + use).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            PriceAgeLine()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("suppliers-need-title")
    }

    @ViewBuilder private func due(_ page: SupplierPage) -> some View {
        if let line = page.line, line.isShort {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Runs out \(SupplyWords.when(line.runsOutInDays)).").mbText(.cardTitle, color: MB.caution)
                Text(SupplyWords.lastDay(line.orderByDays)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        } else if let line = page.line {
            Text(line.onTheWay > 0 ? "On the way, \(SupplyWords.arrives(line.arrivesInDays ?? 1))." : "Lasts \(SupplyWords.left(line.runsOutInDays)).")
                .mbText(.caption, color: MB.inkSoft)
        }
        if let weeks = page.current?.noticeWeeksLeft {
            MBStatusPill(text: SupplierListModel.noticeLine(weeks: weeks), state: .tight)
                .accessibilityIdentifier("suppliers-notice")
        }
    }

    private func line(_ page: SupplierPage, _ o: SupplierOffer) -> some View {
        let mine: Bool = o.sellerID == page.current?.sellerID
        let late: Int = o.history.filter { !$0.onTime }.count
        let first: String = o.character.isEmpty ? page.about(o) : o.character
        let about: String = o.history.isEmpty ? first : first + ", " + SupplyWords.record(o.history).lowercased()
        let far: String? = o.isService ? nil : page.places.lines[o.sellerID].flatMap { (l: String) -> String? in l.components(separatedBy: ", ").count > 1 ? l.components(separatedBy: ", ").last : nil }
        return Button { opened = SupplierProfileRoute(good: need.good, sellerID: o.sellerID) } label: {
            HStack(spacing: MB.Space.m) {
                seller(page, o)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(page.title(o)).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(about).mbText(.caption, color: late > 1 ? MB.loss : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    if mine { MBStatusPill(text: "Yours", state: .ok).accessibilityIdentifier("suppliers-yours") }
                    if o.isFull && !mine { MBStatusPill(text: "Full", state: .closed) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(SupplierWords.money(o.listedPrice * Double(page.shown), page.currency)).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
                    if let far { Text(far).mbText(.caption, color: MB.inkSoft).lineLimit(1) }
                    if !o.isService { Text(SupplyWords.left(max(1, o.deliveryDays))).mbText(.caption, color: MB.inkSoft).lineLimit(1) }
                }
                .layoutPriority(1)
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .opacity(o.isFull && !mine ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("supplier-row-\(o.sellerID)")
    }

    @ViewBuilder private func seller(_ page: SupplierPage, _ o: SupplierOffer) -> some View {
        if o.source == .government {
            let art: String = SupplierPage.harbourArt(o.sellerID, among: page.offers.filter { $0.source == .government }.map(\.sellerID))
            MBArt(.file(art)).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
        } else if let e = store.engine, let id = o.companyID, let co = e.state.company(id) {
            CompanyCrest(art: TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: co.type), mark: e.businessMark(co), size: .s44, label: o.sellerName)
        } else {
            SupplierGoodPicture(good: GoodID(rawValue: need.good), name: page.name)
        }
    }

    @ViewBuilder private func own(_ page: SupplierPage) -> some View {
        if page.current?.isOwn == true {
            Button { endOwn() } label: { MBRow(title: "Stop using my own", subtitle: "It stops at once", chevron: true) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("supplier-cancel")
        } else if let row = page.row, row.ownStock > 0 {
            Button { useOwn() } label: { MBRow(title: "Use my own", subtitle: "From your farms and factories", chevron: true) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("suppliers-own-\(need.good)")
        }
    }

    private func useOwn() {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierSetOwn(companyID: id, good: good) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("Your own production now supplies this.", tone: "good") }
    }

    private func endOwn() {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierEnd(companyID: id, good: good, sellerID: nil) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") }
    }

    @ViewBuilder private func action(_ page: SupplierPage) -> some View {
        let good = GoodID(rawValue: need.good)
        if page.byHand, !page.isService, let line = page.line, page.current != nil, line.onTheWay == 0 || line.isShort {
            let id: Int = companyID
            let read: SupplyCostSummary? = store.summary("supplyCost.\(id).\(need.good)") { (e: GameEngine) -> SupplyCostSummary in SupplyCostSummary(cost: e.supplyOrderCost(companyID: id, good: good)) }
            VStack(spacing: MB.Space.s) {
                Button { order(good) } label: {
                    Text("Order \(SupplierListModel.amountWords(line.orderUnits, unit: page.unit)), \(SupplierWords.money(read?.cost ?? 0, page.currency))").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("supplier-order")
                Text(SupplyWords.arrival(lead: line.leadDays, runsOut: line.runsOutInDays)).mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        } else if !page.byHand, let c = page.current {
            Text("Your manager orders from \(c.sellerName).").mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private func order(_ good: GoodID) {
        let id: Int = companyID
        let result: SupplyOrderResult? = store.act { (e: inout GameEngine) -> SupplyOrderResult in e.orderSupply(companyID: id, good: good) }
        if let result { store.show(SupplyWords.ordered(result), tone: result.orders > 0 ? "good" : "warn") }
    }
}
