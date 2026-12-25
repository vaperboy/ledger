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

struct SupplierListScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var need: SupplierNeedRoute
    @State private var opened: SupplierProfileRoute?
    @State private var pending: PendingAction?
    @State private var sort: SupplierSort = .price

    var body: some View {
        let good = GoodID(rawValue: need.good)
        if let e = store.engine, let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            let row: SupplierGoodRow? = e.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }
            let offers: [SupplierOffer] = e.supplierOffers(companyID: companyID, good: good)
            let contracts: [SupplierContractRow] = row?.contracts ?? []
            let current: SupplierContractRow? = contracts.first
            let places: SupplierPlacesSummary? = store.summary("supplierPlaces.\(companyID).\(need.good)") { (engine: GameEngine) -> SupplierPlacesSummary in
                SupplierPlacesSummary.make(engine, companyID: companyID, good: good)
            }
            let models: [SupplierRowModel] = SupplierListModel.sorted(SupplierListModel.rows(offers: offers, current: current, cur: cur, places: places?.lines ?? [:], metres: places?.metres ?? [:]), by: sort, offers: offers)
            let loose: [SupplierContractRow] = contracts.filter { (c: SupplierContractRow) -> Bool in !models.contains { $0.id == c.sellerID } }
            let read: LocalImportRead? = e.localImport(companyID: companyID, good: good)
            let unit: String = row?.unitName ?? ""
            let name: String = row?.name ?? need.good
            let service: Bool = row?.isService ?? false
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    header(name, offers: offers, unit: unit, cur: cur)
                    abroad(read, unit: unit, weekly: offers.first?.weeklyOrder ?? 0, cur: cur)
                    ForEach(loose) { (c: SupplierContractRow) in
                        looseContract(c, unit: unit, cur: cur, offers: offers, read: read, towns: places?.towns ?? [:])
                    }
                    if let row, row.ownStock > 0, current?.isOwn != true {
                        Button("Use my own") { useOwn() }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .mbFixedUnlessLarge()
                            .accessibilityIdentifier("suppliers-own-\(need.good)")
                    }
                    if models.isEmpty {
                        MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
                            .accessibilityIdentifier("suppliers-empty")
                    } else {
                        MBSegmented(selection: $sort, items: SupplierSort.offered(isService: service), title: \.title, label: "Sort suppliers", identifier: { "suppliers-sort-\($0.title)" })
                        LazyVStack(spacing: 0) {
                            ForEach(models) { (m: SupplierRowModel) in
                                if let c = contracts.first(where: { (c: SupplierContractRow) -> Bool in c.sellerID == m.id }) {
                                    yours(m, c, good: good, name: name, unit: unit, cur: cur, offers: offers, read: read, towns: places?.towns ?? [:])
                                } else {
                                    line(m, good: good, name: name)
                                }
                                if m.id != models.last?.id { MBHairline() }
                            }
                        }
                        .animation(MBMotion.enter, value: sort)
                    }
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("suppliers-list")
            .mbScreen(title: "Suppliers", subtitle: co.name)
            .navigationDestination(item: $opened) { (r: SupplierProfileRoute) in SupplierProfileScreen(companyID: companyID, route: r).modifier(CompanyColours(companyID: companyID)) }
            .mbConfirm($pending)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .mbScreen(title: "Suppliers")
        }
    }

    private func header(_ name: String, offers: [SupplierOffer], unit: String, cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(name).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("suppliers-need-title")
            if let average = GameEngine.averageSupplierPrice(offers), let first = offers.first {
                let shown: Int = SupplierListModel.shownUnits(weekly: first.weeklyOrder, pack: first.packUnits)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(SupplierWords.money(average * Double(shown), cur))
                        .mbText(.bigFigure, color: MB.inkBright)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(SupplierListModel.usualLine(shownUnits: shown, unit: unit)).mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, MB.Space.s)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func abroad(_ read: LocalImportRead?, unit: String, weekly: Int, cur: Currency) -> some View {
        if let read, read.importPrice != nil {
            let shown: Int = SupplierListModel.shownUnits(weekly: weekly, pack: read.packUnits)
            let gap: String? = read.importExtra.map { (x: Double) -> String in
                "Imported costs \(SupplierWords.money(abs(x) * Double(shown), cur)) \(x < 0 ? "less" : "more") \(SupplierListModel.perShown(shownUnits: shown, unit: unit))"
            }
            NavigationLink { LocalImportScreen(companyID: companyID, good: need.good) } label: {
                MBRow(title: "Local or imported", subtitle: gap ?? "Only imports right now", chevron: true)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("suppliers-local-import")
        }
    }

    private func yours(_ m: SupplierRowModel, _ c: SupplierContractRow, good: GoodID, name: String, unit: String, cur: Currency,
                       offers: [SupplierOffer], read: LocalImportRead?, towns: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your supplier").mbText(.overline, color: MB.inkFaint)
            line(m, good: good, name: name)
            Button { opened = SupplierProfileRoute(good: need.good, sellerID: m.id) } label: {
                terms(c, unit: unit, cur: cur)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows this supplier, where you can end it")
            .accessibilityIdentifier("supplier-cancel-\(m.id)")
            notice(c)
            advice(c, unit: unit, cur: cur, offers: offers, read: read, towns: towns)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .padding(.vertical, MB.Space.s)
    }

    private func looseContract(_ c: SupplierContractRow, unit: String, cur: Currency, offers: [SupplierOffer], read: LocalImportRead?, towns: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your supplier").mbText(.overline, color: MB.inkFaint)
            Text(c.isOwn ? "Your own production" : c.sellerName).mbText(.name, color: MB.ink)
            terms(c, unit: unit, cur: cur)
            notice(c)
            advice(c, unit: unit, cur: cur, offers: offers, read: read, towns: towns)
            if c.noticeWeeksLeft == nil {
                Button("End this supplier") { if c.isOwn { confirmEndOwn() } else { confirmCancel(c.sellerName) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .mbFixedUnlessLarge()
                    .accessibilityIdentifier("supplier-cancel-\(c.sellerID ?? "own")")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func terms(_ c: SupplierContractRow, unit: String, cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(SupplierListModel.weeklyLine(c, unit: unit, cur: cur)).mbText(.caption, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let covers = SupplierListModel.coverageLine(c.coverage) {
                Text(covers).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
            if let group = SupplierListModel.groupLine(c.groupRate) {
                Text(group).mbText(.caption, color: MB.gain).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func notice(_ c: SupplierContractRow) -> some View {
        if let weeks = c.noticeWeeksLeft {
            MBStatusPill(text: SupplierListModel.noticeLine(weeks: weeks), state: .tight)
                .accessibilityIdentifier("suppliers-notice-\(c.id)")
        }
    }

    @ViewBuilder private func advice(_ c: SupplierContractRow, unit: String, cur: Currency, offers: [SupplierOffer], read: LocalImportRead?, towns: [String: String]) -> some View {
        if let quality = SupplierListModel.qualityLine(read, sellerID: c.sellerID) {
            Text(quality).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("suppliers-quality")
        }
        if let best = SupplierListModel.cheaper(than: c, in: offers) {
            let shown: Int = SupplierListModel.shownUnits(weekly: best.weeklyOrder, pack: best.packUnits)
            let paid: Double = offers.first { (o: SupplierOffer) -> Bool in o.sellerID == c.sellerID }?.priceAfterGroup ?? c.priceAfterGroup
            let who: String = SupplierListModel.otherName(best, current: c.sellerName, town: towns[best.sellerID])
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("\(who) sells it \(SupplierWords.money((paid - best.priceAfterGroup) * Double(shown), cur)) cheaper \(SupplierListModel.perShown(shownUnits: shown, unit: unit))")
                    .mbText(.caption, color: MB.caution)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Switch") { switchTo(best) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .mbFixedUnlessLarge()
                    .accessibilityIdentifier("suppliers-switch")
            }
        }
    }

    private func line(_ m: SupplierRowModel, good: GoodID, name: String) -> some View {
        Button { opened = SupplierProfileRoute(good: need.good, sellerID: m.id) } label: {
            HStack(spacing: MB.Space.m) {
                logo(m, good: good, name: name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(m.name).mbText(.name, color: MB.ink).lineLimit(1).minimumScaleFactor(0.8)
                    Text(SupplierListModel.detail(m, sort: sort)).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(m.priceText).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
                    if let c = m.comparison { Text(c).mbText(.micro, color: MB.inkSoft).lineLimit(1) }
                    if m.isFull && !m.isCurrent { MBStatusPill(text: "Full", state: .closed) }
                }
                .layoutPriority(1)
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .opacity(m.isFull && !m.isCurrent ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("supplier-row-\(m.id)")
    }

    @ViewBuilder private func logo(_ m: SupplierRowModel, good: GoodID, name: String) -> some View {
        if m.source == .government {
            SupplierGoodPicture(good: good, name: name)
        } else if let e = store.engine, let id = m.companyID, let co = e.state.company(id) {
            CompanyCrest(art: TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: co.type), mark: e.businessMark(co), size: .s44, label: m.name)
        } else {
            SupplierGoodPicture(good: good, name: name)
        }
    }

    private func switchTo(_ offer: SupplierOffer) {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let seller: String = offer.sellerID
        let result: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in e.supplierChoose(companyID: id, good: good, sellerID: seller) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("\(offer.sellerName) is now your supplier.", tone: "good") }
    }

    private func useOwn() {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierSetOwn(companyID: id, good: good) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("Your own production now supplies this.", tone: "good") }
    }

    private func confirmEndOwn() {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        pending = PendingAction(title: "End this supplier?", message: "Your own production stops supplying this business at once. Nothing is charged.", button: "End this supplier", destructive: true) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierEnd(companyID: id, good: good, sellerID: nil) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }

    private func confirmCancel(_ seller: String) {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        pending = PendingAction(title: "End this supplier?", message: "\(seller) keeps supplying for one more week. Nothing else is charged.", button: "End this supplier", destructive: true) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierCancel(companyID: id, good: good) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}
