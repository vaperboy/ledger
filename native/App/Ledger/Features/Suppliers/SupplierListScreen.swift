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
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    header(row?.name ?? need.good, read: e.supplierHeader(companyID: companyID, good: good), cur: cur)
                    abroad(e.localImport(companyID: companyID, good: good), cur: cur)
                    ForEach(contracts) { (c: SupplierContractRow) in contract(c, cur: cur) }
                    if let cheaper = e.cheaperSupplier(companyID: companyID, good: good) {
                        Text(SupplierListModel.cheaperLine(cheaper.sellerName, amount: MBMoneyFormat.price(cheaper.weeklySaving, cur).text))
                            .mbText(.caption, color: MB.caution)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("suppliers-cheaper")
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
                        MBSegmented(selection: $sort, items: SupplierSort.offered(isService: row?.isService == true), title: \.title, label: "Sort suppliers", identifier: { "suppliers-sort-\($0.title)" })
                        LazyVStack(spacing: 0) {
                            ForEach(models) { (m: SupplierRowModel) in
                                line(m, good: good, name: row?.name ?? need.good)
                                if m.id != models.last?.id { MBHairline() }
                            }
                        }
                        .animation(MBMotion.enter, value: sort)
                    }
                }
                .padding(.horizontal, MB.Space.page)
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

    private func header(_ name: String, read: SupplierHeaderRead?, cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(name).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("suppliers-need-title")
            if let read {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(MBMoneyFormat.price(read.packPrice, cur).text)
                        .mbText(.bigFigure, color: MB.inkBright)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    ForEach(read.captions, id: \.self) { (line: String) in
                        Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, MB.Space.s)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func abroad(_ read: LocalImportRead?, cur: Currency) -> some View {
        if let read, read.importPrice != nil {
            let gap: String? = read.importExtra.map { (x: Double) -> String in
                "Imported costs \(MBMoneyFormat.price(abs(x) * Double(read.packUnits), cur).text) \(x < 0 ? "less" : "more") per \(read.packName)"
            }
            NavigationLink { LocalImportScreen(companyID: companyID, good: need.good) } label: {
                MBRow(title: "Local or imported", subtitle: gap ?? "Only imports right now", chevron: true)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("suppliers-local-import")
        }
    }

    private func contract(_ c: SupplierContractRow, cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(SupplierListModel.contractLine(c, weekly: MBMoneyFormat.price(c.weeklyCost, cur).text))
                .mbText(.caption, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(c.coverage >= 1 ? "Covers the whole weekly need" : "Covers \(Figures.percent(c.coverage, decimals: 0)) of the weekly need")
                .mbText(.caption, color: MB.inkSoft)
            if c.isOwn { Text("At cost").mbText(.caption, color: MB.inkSoft) }
            if c.groupRate > 0 {
                Text("Group discount \(Figures.percent(c.groupRate, decimals: 0))").mbText(.caption, color: MB.gain)
            }
            if let weeks = c.noticeWeeksLeft {
                MBStatusPill(text: SupplierListModel.noticeLine(weeks: weeks), state: .tight)
                    .accessibilityIdentifier("suppliers-notice-\(c.id)")
            } else {
                Button("End this supplier") { if c.isOwn { confirmEndOwn() } else { confirmCancel(c.sellerName) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .mbFixedUnlessLarge()
                    .accessibilityIdentifier("supplier-cancel-\(c.sellerID ?? "own")")
            }
        }
    }

    private func line(_ m: SupplierRowModel, good: GoodID, name: String) -> some View {
        Button { opened = SupplierProfileRoute(good: need.good, sellerID: m.id) } label: {
            HStack(spacing: MB.Space.m) {
                logo(m, good: good, name: name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(m.name).mbText(.name, color: MB.ink).lineLimit(2)
                    Text(detail(m)).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(m.priceText).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
                    if let c = m.comparison { Text(c).mbText(.micro, color: MB.inkSoft) }
                    if m.isCurrent { MBStatusPill(text: "Yours", state: .ok) } else if m.isFull { MBStatusPill(text: "Full", state: .closed) }
                }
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

    private func detail(_ m: SupplierRowModel) -> String {
        let reliability: String = SupplierListModel.reliabilityText(m.reliability)
        let delivery: String? = m.isService ? nil : m.deliveryDays == 1 ? "1 day" : "\(m.deliveryDays) days"
        return [m.tag ?? m.character, m.place, reliability, delivery].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    @ViewBuilder private func logo(_ m: SupplierRowModel, good: GoodID, name: String) -> some View {
        if m.source == .government {
            MBIconView(.building, size: 28, color: MB.brass).frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
        } else if let e = store.engine, let id = m.companyID, let co = e.state.company(id) {
            CompanyCrest(art: TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: co.type), mark: e.businessMark(co), size: .s44, label: m.name)
        } else {
            SupplierGoodPicture(good: good, name: name)
        }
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
