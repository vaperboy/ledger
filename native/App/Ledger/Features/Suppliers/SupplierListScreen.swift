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

struct SupplierDealRoute: Hashable, Identifiable {
    var id: String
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
    @State private var dealOpened: SupplierDealRoute?
    @State private var sort: SupplierSort = .price
    @State private var selected: String?
    @State private var refusal: String?

    private static let ownID = "own"

    var body: some View {
        if let e = store.engine, let page = read(e) {
            let sorted: [SupplierRowModel] = SupplierListModel.sorted(SupplierListModel.rows(offers: page.offers, current: page.current, cur: page.currency, places: page.places.lines, metres: page.places.metres),
                                                                      by: sort, offers: page.offers)
            let models: [SupplierRowModel] = sorted.filter { $0.source == .ownCompany } + sorted.filter { $0.source != .ownCompany }
            let pick: String? = selected ?? (ownFirst(page) ? Self.ownID : best(page)?.sellerID)
            let ownPicked: Bool = pick == Self.ownID && hasOwn(page)
            let chosen: SupplierOffer? = ownPicked ? nil : page.offers.first { $0.sellerID == pick } ?? best(page)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    header(page)
                    notice(page)
                    PriceAgeLine()
                    if models.isEmpty && !hasOwn(page) {
                        MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
                            .accessibilityIdentifier("suppliers-empty")
                    } else {
                        MBSegmented(selection: $sort, items: SupplierSort.offered(isService: page.isService), title: \.title, label: "Sort suppliers", identifier: { "suppliers-sort-\($0.title)" })
                        VStack(spacing: MB.Space.xs) {
                            if hasOwn(page) { ownLine(page, on: ownPicked) }
                            ForEach(models) { (m: SupplierRowModel) in
                                if let o = page.offers.first(where: { $0.sellerID == m.id }) { line(page, o, on: o.sellerID == chosen?.sellerID) }
                            }
                        }
                        .animation(MBMotion.enter, value: sort)
                    }
                    action(page, chosen, ownPicked: ownPicked)
                    stopOwn(page)
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("suppliers-list")
            .mbScreen(title: page.name, subtitle: "Suppliers for " + page.companyName)
            .environment(\.mbFeedbackBelow, true)
            .task { await PlayerMarketGateway.shared.syncPrices(store: store) }
            .navigationDestination(item: $opened) { (r: SupplierProfileRoute) in SupplierProfileScreen(companyID: companyID, route: r).modifier(CompanyColours(companyID: companyID)) }
            .navigationDestination(item: $dealOpened) { (r: SupplierDealRoute) in SupplyDealScreen(dealID: r.id).modifier(CompanyColours(companyID: companyID)) }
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

    private func hasOwn(_ page: SupplierPage) -> Bool { !page.isService && (page.current?.isOwn == true || (page.row?.ownStock ?? 0) > 0) }

    private func ownFirst(_ page: SupplierPage) -> Bool { page.current?.isOwn == true || (page.byHand && hasOwn(page)) }

    private func best(_ page: SupplierPage) -> SupplierOffer? {
        let open: [SupplierOffer] = page.offers.filter { !$0.isFull && $0.listedPrice > 0 }
        let cheapest: ([SupplierOffer]) -> SupplierOffer? = { (list: [SupplierOffer]) -> SupplierOffer? in list.min { (a: SupplierOffer, b: SupplierOffer) -> Bool in a.listedPrice < b.listedPrice } }
        let mine: [SupplierOffer] = page.byHand ? open.filter { $0.source == .ownCompany } : []
        return cheapest(mine) ?? cheapest(open) ?? page.currentOffer ?? page.offers.first
    }

    private func ownLine(_ page: SupplierPage, on: Bool) -> some View {
        let mine: Bool = page.current?.isOwn == true
        let held: Int = page.row?.ownStock ?? 0
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            refusal = nil
            selected = Self.ownID
        } label: {
            HStack(spacing: MB.Space.m) {
                SupplierGoodPicture(good: GoodID(rawValue: need.good), name: page.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Your own production").mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if mine { MBStatusPill(text: "You buy here", state: .ok).accessibilityIdentifier("suppliers-yours") }
                    Text("You hold " + SupplierListModel.amountWords(held, unit: page.unit)).mbText(.caption, color: held > 0 ? MB.inkSoft : MB.caution)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("No charge").mbText(.rowFigure, color: MB.inkBright).lineLimit(1).layoutPriority(1)
            }
            .padding(MB.Space.s)
            .frame(minHeight: MB.Space.row)
            .overlay { shape.strokeBorder(on ? MB.brass : Color.clear, lineWidth: MB.Stroke.icon) }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("suppliers-own-\(need.good)")
    }

    private func header(_ page: SupplierPage) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                SupplierGoodPicture(good: GoodID(rawValue: need.good), name: page.name, size: 64)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(headline(page)).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    Text(note(page)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            MBFacts(facts: facts(page))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("suppliers-need-title")
    }

    private func headline(_ page: SupplierPage) -> String {
        if page.current == nil { return "\(page.name): no supplier yet." }
        guard let line = page.line else { return page.name }
        if line.isShort || line.runsOutInDays == 0 { return "\(page.name) runs out \(SupplyWords.when(line.runsOutInDays))." }
        return "\(page.name) lasts \(SupplyWords.left(line.runsOutInDays))."
    }

    private func note(_ page: SupplierPage) -> String {
        guard let current = page.current else { return "Nobody brings this yet." }
        if current.isOwn { return "Your own production supplies this." }
        let history: [SupplierWeekRecord] = page.currentOffer?.history ?? []
        if history.isEmpty { return "\(current.sellerName) supplies you." }
        let late: Int = history.filter { !$0.onTime }.count
        return late == 0 ? "\(current.sellerName) is always on time." : "\(current.sellerName) was late \(late) of \(history.count) times."
    }

    private func facts(_ page: SupplierPage) -> [MBFact] {
        let weekly: Int = page.line?.perWeek ?? page.offers.first?.weeklyOrder ?? page.row?.weeklyUnits ?? 0
        var out: [MBFact] = [MBFact(value: SupplierListModel.amountWords(weekly, unit: page.unit), label: "you use a week")]
        if let line = page.line {
            out.append(MBFact(value: SupplyWords.left(line.runsOutInDays), label: "left", note: line.isShort ? "too little" : nil,
                              tone: line.isShort ? MB.loss : MB.inkBright, noteTone: MB.loss))
        }
        if let average = page.average {
            out.append(MBFact(value: SupplierWords.money(average * Double(page.shown), page.currency), label: SupplierPage.averageLabel(page.shown, unit: page.unit)))
        }
        return out
    }

    @ViewBuilder private func notice(_ page: SupplierPage) -> some View {
        if let line = page.line, line.onTheWay > 0 {
            Text("On the way, \(SupplyWords.arrives(line.arrivesInDays ?? 1)).").mbText(.caption, color: MB.inkSoft)
        }
        if let weeks = page.current?.noticeWeeksLeft {
            MBStatusPill(text: SupplierListModel.noticeLine(weeks: weeks), state: .tight)
                .accessibilityIdentifier("suppliers-notice")
        }
    }

    private func line(_ page: SupplierPage, _ o: SupplierOffer, on: Bool) -> some View {
        let mine: Bool = o.sellerID == page.current?.sellerID
        let late: Int = o.history.filter { !$0.onTime }.count
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            refusal = nil
            selected = o.sellerID
        } label: {
            HStack(spacing: MB.Space.m) {
                seller(page, o)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(page.title(o)).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if mine { MBStatusPill(text: "You buy here", state: .ok).accessibilityIdentifier("suppliers-yours") }
                    if o.isFull && !mine { MBStatusPill(text: "Full", state: .closed) }
                    Text(page.about(o)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Text(SupplyWords.record(o.history)).mbText(.caption, color: o.history.isEmpty ? MB.inkSoft : late == 0 ? MB.gain : MB.loss)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                amount(page, o)
            }
            .padding(MB.Space.s)
            .frame(minHeight: MB.Space.row)
            .overlay { shape.strokeBorder(on ? MB.brass : Color.clear, lineWidth: MB.Stroke.icon) }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .opacity(o.isFull && !mine ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("supplier-row-\(o.sellerID)")
    }

    private func amount(_ page: SupplierPage, _ o: SupplierOffer) -> some View {
        let gap: Double = page.average.map { (o.listedPrice - $0) * Double(page.shown) } ?? 0
        let near: Bool = page.average.map { abs(o.listedPrice - $0) < $0 * 0.005 } ?? true
        let against: String = near ? "about average" : SupplierWords.money(abs(gap), page.currency) + (gap < 0 ? " below average" : " above average")
        return VStack(alignment: .trailing, spacing: MB.Space.xxs) {
            Text(SupplierWords.money(o.listedPrice * Double(page.shown), page.currency)).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
            Text("for " + SupplierListModel.amountWords(page.shown, unit: page.unit)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            Text(against).mbText(.caption, color: near ? MB.inkSoft : gap < 0 ? MB.gain : MB.loss).multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .layoutPriority(1)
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

    @ViewBuilder private func stopOwn(_ page: SupplierPage) -> some View {
        if page.current?.isOwn == true {
            Button { endOwn() } label: { MBRow(title: "Stop using my own", subtitle: "It stops at once", chevron: true) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("supplier-cancel")
        }
    }

    private func useOwn() {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierSetOwn(companyID: id, good: good) }
        if case .refused(let why)? = result {
            refusal = why
        } else {
            selected = nil
            store.show("Your own production now supplies this.", tone: "good")
        }
    }

    private func endOwn() {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierEnd(companyID: id, good: good, sellerID: nil) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") }
    }

    @ViewBuilder private func action(_ page: SupplierPage, _ chosen: SupplierOffer?, ownPicked: Bool) -> some View {
        VStack(spacing: MB.Space.s) {
            if let refusal {
                Text(refusal).mbText(.caption, color: MB.caution).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("supplier-refusal")
            }
            if ownPicked && page.current?.isOwn != true {
                Button { refusal = nil; useOwn() } label: { Text("Use my own").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("supplier-sign")
                order(page, main: false)
            } else if let chosen, chosen.sellerID != page.current?.sellerID {
                Button { sign(chosen, page) } label: { Text(chosen.isFull ? "Full" : "Buy from " + page.title(chosen)).frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(chosen.isFull)
                    .accessibilityIdentifier("supplier-sign")
                footnote(change(page, chosen), chosen, page)
                order(page, main: false)
            } else {
                order(page, main: true)
                if !page.byHand, let c = page.current {
                    Text("Your manager orders from \(c.sellerName).").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                }
                if let chosen { footnote("", chosen, page) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func change(_ page: SupplierPage, _ o: SupplierOffer) -> String {
        let units: Double = Double(o.weeklyOrder)
        guard let mine = page.currentOffer else { return SupplierWords.money(o.listedPrice * units, page.currency) + " a week." }
        let gap: Double = (o.listedPrice - mine.listedPrice) * units
        if abs(gap) < 0.005 { return "Costs the same a week." }
        return SupplierWords.money(abs(gap), page.currency) + (gap < 0 ? " less a week." : " more a week.")
    }

    private func footnote(_ words: String, _ o: SupplierOffer, _ page: SupplierPage) -> some View {
        HStack(spacing: MB.Space.xs) {
            if !words.isEmpty { Text(words).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            Button("See the seller") { see(o, page) }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier("supplier-see")
        }
    }

    private func see(_ o: SupplierOffer, _ page: SupplierPage) {
        MBHaptics.play(.tick)
        if o.sellerID == page.current?.sellerID, let deal = store.engine?.supplyDealID(sellerID: o.sellerID) {
            dealOpened = SupplierDealRoute(id: deal)
        } else {
            opened = SupplierProfileRoute(good: need.good, sellerID: o.sellerID)
        }
    }

    @ViewBuilder private func order(_ page: SupplierPage, main: Bool) -> some View {
        let good = GoodID(rawValue: need.good)
        if page.byHand, !page.isService, let line = page.line, let current = page.current, current.isOwn || line.onTheWay == 0 || line.isShort {
            let id: Int = companyID
            let read: SupplyCostSummary? = store.summary("supplyCost.\(id).\(need.good)") { (e: GameEngine) -> SupplyCostSummary in SupplyCostSummary(cost: e.supplyOrderCost(companyID: id, good: good)) }
            let amount: String = "Order \(SupplierListModel.amountWords(line.orderUnits, unit: page.unit))"
            let words: String = current.isOwn ? amount : amount + ", " + SupplierWords.money(read?.cost ?? 0, page.currency)
            let from: String = current.isOwn ? "your own production" : current.sellerName
            if main {
                Button { place(good) } label: { Text(words).frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("supplier-order")
                Text(SupplyWords.arrival(lead: line.leadDays, runsOut: line.runsOutInDays)).mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Button { place(good) } label: { Text(words + " from " + from).frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("supplier-order")
            }
        }
    }

    private func place(_ good: GoodID) {
        let id: Int = companyID
        let result: SupplyOrderResult? = store.act { (e: inout GameEngine) -> SupplyOrderResult in e.orderSupply(companyID: id, good: good) }
        if let result { store.show(SupplyWords.ordered(result), tone: result.orders > 0 ? "good" : "warn") }
    }

    private func sign(_ o: SupplierOffer, _ page: SupplierPage) {
        refusal = nil
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let seller: String = o.sellerID
        let name: String = page.title(o)
        Task { @MainActor in
            if let why = await SupplierSigning.choose(store: store, companyID: id, good: good, sellerID: seller) {
                MBHaptics.play(.refuse)
                refusal = why
            } else {
                selected = nil
                store.show("\(name) is now your supplier.", tone: "good")
            }
        }
    }
}
