import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct SupplyCostSummary: ScreenSummary {
    var cost: Double = 0
}

struct CompanySuppliers: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var opened: SupplierNeedRoute?

    var body: some View {
        let rows: [SupplierGoodRow] = engine.supplierGoods(companyID: company.id)
        let hours: [SupplierGoodRow] = SupplierListModel.missingFirst(rows.filter(\.isService))
        let outlook: SupplyOutlook? = engine.supplyOutlook(companyID: company.id)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            openingOrder
            if let outlook, !outlook.lines.isEmpty {
                header(outlook)
                VStack(spacing: 0) {
                    ForEach(outlook.lines) { (l: SupplyLine) in
                        MBHairline()
                        line(l, rows.first { (r: SupplierGoodRow) -> Bool in r.good == l.good }, byHand: outlook.byHand)
                    }
                }
                if !outlook.short.isEmpty { order(outlook) }
            } else {
                MBEmptyState(drawing: .emptySupply, title: "This business buys no goods.")
                    .accessibilityIdentifier("empty-supply")
            }
            NavigationLink { SuppliesMoreScreen(companyID: company.id, hours: hours) } label: {
                MBMoreLine(detail: hours.isEmpty ? "Deals, feedback" : "Bought hours, deals, feedback")
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("suppliers-more")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .navigationDestination(item: $opened) { (r: SupplierNeedRoute) in SupplierListScreen(companyID: company.id, need: r).modifier(CompanyColours(companyID: company.id)) }
    }

    @ViewBuilder private var openingOrder: some View {
        if company.status == .setup, let setUp = engine.companySetUp(companyID: company.id), let step = setUp.steps.first(where: { $0.kind == .goods }), !step.done {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Your first goods").mbText(.cardTitle)
                Text(setUp.isBlocked(step) ? "Pick what to sell first." : "About \(engine.currency(for: company).amount(step.cost)). They are yours before you open.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Order the first goods") { orderFirst() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(setUp.isBlocked(step))
                    .coachAnchor(.openingOrder, enabled: !setUp.isBlocked(step))
                    .accessibilityIdentifier("setup-stock")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func orderFirst() {
        let id: Int = company.id
        if store.act({ $0.orderOpeningStock(companyID: id) }) == true {
            MBHaptics.play(.stamp)
            store.show("The first goods are ordered.", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("Not enough cash for the first goods.", tone: "warn")
        }
    }

    private func header(_ outlook: SupplyOutlook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(SupplyWords.headline(outlook)).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("supplies-headline")
            Text(SupplyWords.detail(outlook)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("supplies-detail")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .coachAnchor(.supplierList, enabled: store.tutorialStep == .suppliers)
    }

    private func line(_ l: SupplyLine, _ row: SupplierGoodRow?, byHand: Bool) -> some View {
        Button { opened = SupplierNeedRoute(good: l.good.rawValue) } label: {
            HStack(spacing: MB.Space.m) {
                SupplierGoodPicture(good: l.good, name: l.name)
                    .overlay {
                        if l.sellerName == nil {
                            RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).strokeBorder(MB.loss, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        }
                    }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(l.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(from(l)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    if l.sellerName != nil {
                        MBProgressBar(fraction: min(1, Double(l.runsOutInDays) / 14), tint: l.isShort ? MB.caution : MB.brass)
                        Text(lasting(l, byHand: byHand)).mbText(.caption, color: l.isShort ? MB.caution : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if l.sellerName == nil {
                    Text("Choose").mbText(.rowFigure, color: MB.ink)
                } else if let c = row?.contracts.first {
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(c.isOwn ? "At cost" : SupplierWords.money(c.unitPrice, engine.currency(for: company))).mbText(.rowFigure, color: MB.ink).lineLimit(1)
                        if !c.isOwn { Text(SupplierListModel.perUnit(row?.unitName ?? "")).mbText(.caption, color: MB.inkSoft).lineLimit(1) }
                    }
                    .layoutPriority(1)
                }
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the sellers")
        .accessibilityIdentifier("suppliers-choose-\(l.good.rawValue)")
    }

    private func from(_ l: SupplyLine) -> String {
        guard let seller = l.sellerName else { return "Nobody sells you these yet" }
        return l.sellerID == nil ? "Your own production" : seller
    }

    private func lasting(_ l: SupplyLine, byHand: Bool) -> String {
        if byHand && l.onTheWay > 0 { return "On the way, \(SupplyWords.arrives(l.arrivesInDays ?? 1))" }
        if l.runsOutInDays == 0 { return "Runs out today" }
        return l.isShort ? "Runs out \(SupplyWords.when(l.runsOutInDays))" : "\(SupplyWords.left(l.runsOutInDays)) left"
    }

    private func order(_ outlook: SupplyOutlook) -> some View {
        let id: Int = company.id
        let read: SupplyCostSummary? = store.summary("supplyCost.\(id)") { (e: GameEngine) -> SupplyCostSummary in SupplyCostSummary(cost: e.shortSupplyCost(companyID: id)) }
        let cost: String = SupplierWords.money(read?.cost ?? 0, engine.currency(for: company))
        return VStack(spacing: MB.Space.s) {
            Button { place() } label: { Text(SupplyWords.button(outlook)).frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("supplies-order")
            Text("\(cost). Tap one to see its sellers.").mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func place() {
        let id: Int = company.id
        let result: SupplyOrderResult? = store.act { (e: inout GameEngine) -> SupplyOrderResult in e.orderShortSupplies(companyID: id) }
        if let result { store.show(SupplyWords.ordered(result), tone: result.orders > 0 ? "good" : "warn") }
    }
}

struct SuppliesMoreScreen: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var hours: [SupplierGoodRow]

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if !hours.isEmpty {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text("Bought hours").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                        MBRowStack {
                            ForEach(hours) { (row: SupplierGoodRow) in
                                NavigationLink { SupplierListScreen(companyID: companyID, need: SupplierNeedRoute(good: row.good.rawValue)).modifier(CompanyColours(companyID: companyID)) } label: {
                                    MBRow(title: row.name, subtitle: SupplierListModel.needLine(row), chevron: true, leading: {
                                        SupplierGoodPicture(good: row.good, name: row.name)
                                    }, trailing: { EmptyView() })
                                }
                                .buttonStyle(MBPressStyle())
                                .accessibilityIdentifier("suppliers-choose-\(row.good.rawValue)")
                            }
                        }
                    }
                }
                MBRowStack {
                    if LaterFeatures.offers(.harbourWarehouse) || store.engine?.hasWarehouse == true {
                        NavigationLink { WarehouseScreen().environment(\.mbCompanyBackdrop, nil).environment(\.mbPlaceGround, nil).environment(\.mbPlaceLook, nil) } label: { MBRow(title: "Harbour warehouse", subtitle: "Cheaper imports for all your companies", chevron: true) }
                            .buttonStyle(MBPressStyle())
                            .accessibilityIdentifier("suppliers-warehouse")
                    }
                    NavigationLink { SupplyDealsScreen() } label: { MBRow(title: "Deals with players", subtitle: "Sent \(SupplyDealWords.every.lowercased())", chevron: true) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("suppliers-deals")
                }
                if LaterFeatures.offers(.deliveryVans) { CompanyVansCard(companyID: companyID) }
                MBFeedbackRow(place: "Supplies")
            }
            .padding(.bottom, MB.Space.l)
        }
        .accessibilityIdentifier("supplies-more")
        .mbScreen(title: "More", subtitle: "Supplies")
        .environment(\.mbFeedbackBelow, true)
    }
}
