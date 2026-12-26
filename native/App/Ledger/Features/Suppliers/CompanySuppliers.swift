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
        let lines: [SupplyLine] = outlook?.lines ?? []
        VStack(alignment: .leading, spacing: MB.Space.l) {
            openingOrder
            if let outlook, !lines.isEmpty || (!hours.isEmpty && company.status != .setup) {
                header(outlook)
                VStack(spacing: 0) {
                    ForEach(lines) { (l: SupplyLine) in
                        MBHairline()
                        line(l, byHand: outlook.byHand)
                    }
                }
                if !outlook.short.isEmpty { order(outlook) }
                if !hours.isEmpty { services(hours) }
            } else if company.status != .setup {
                MBEmptyState(drawing: .emptySupply, title: "This business buys no goods.")
                    .accessibilityIdentifier("empty-supply")
            }
            NavigationLink { SuppliesMoreScreen(companyID: company.id) } label: {
                MBMoreLine(detail: "Deals, feedback")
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
            Text(outlook.lines.isEmpty ? "Nothing runs out." : SupplyWords.headline(outlook)).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("supplies-headline")
            Text(outlook.lines.isEmpty ? "Bought hours are paid as they are used." : SupplyWords.detail(outlook)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("supplies-detail")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .coachAnchor(.supplierList, enabled: store.tutorialStep == .suppliers)
    }

    private func line(_ l: SupplyLine, byHand: Bool) -> some View {
        let coming: Bool = byHand && l.onTheWay > 0 && !l.isShort
        let words: (top: String, bottom: String) = coming ? ("On the way", SupplyWords.when(l.arrivesInDays ?? 1)) : SupplyWords.stock(l.runsOutInDays, short: l.isShort)
        let from: String = l.sellerName.map { (name: String) -> String in seller(name, id: l.sellerID, good: l.good) } ?? "Nobody sells you these yet"
        return row(good: l.good, name: l.name, from: from, missing: l.sellerName == nil) {
            if l.sellerName == nil {
                Text("Choose").mbText(.rowFigure, color: MB.ink)
            } else {
                trailing(words.top, words.bottom, tint: l.isShort ? MB.caution : MB.gain)
            }
        }
    }

    private func services(_ hours: [SupplierGoodRow]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Bought hours").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("supplies-hours")
            VStack(spacing: 0) {
                ForEach(hours) { (r: SupplierGoodRow) in
                    MBHairline()
                    service(r)
                }
            }
        }
    }

    private func service(_ r: SupplierGoodRow) -> some View {
        let contract: SupplierContractRow? = r.contracts.first
        let from: String = contract.map { (c: SupplierContractRow) -> String in seller(c.sellerName, id: c.sellerID, good: r.good) } ?? "Nobody sells you these yet"
        return row(good: r.good, name: r.name, from: from, missing: contract == nil) {
            if contract == nil {
                Text("Choose").mbText(.rowFigure, color: MB.ink)
            } else {
                trailing("Paid", "as used", tint: MB.ink)
            }
        }
    }

    private func seller(_ name: String, id: String?, good: GoodID) -> String {
        guard let id else { return "From your own production" }
        let companyID: Int = company.id
        let places: SupplierPlacesSummary? = store.summary("supplierPlaces.\(companyID).\(good.rawValue)") { (e: GameEngine) -> SupplierPlacesSummary in
            SupplierPlacesSummary.make(e, companyID: companyID, good: good)
        }
        let who: String = name == ComputerLandlords.governmentImportsName ? "the government" : name
        let town: String = places?.towns[id] ?? ""
        return town.isEmpty ? "From " + who : "From \(who), \(town)"
    }

    private func trailing(_ top: String, _ bottom: String, tint: Color) -> some View {
        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
            Text(top).mbText(.rowFigure, color: tint).lineLimit(1)
            Text(bottom).mbText(.caption, color: MB.inkSoft).lineLimit(1)
        }
        .layoutPriority(1)
    }

    private func row<Trailing: View>(good: GoodID, name: String, from: String, missing: Bool, @ViewBuilder trailing: () -> Trailing) -> some View {
        Button { opened = SupplierNeedRoute(good: good.rawValue) } label: {
            HStack(spacing: MB.Space.m) {
                SupplierGoodPicture(good: good, name: name)
                    .overlay {
                        if missing {
                            RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).strokeBorder(MB.loss, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        }
                    }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(from).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the sellers")
        .accessibilityIdentifier("suppliers-choose-\(good.rawValue)")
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

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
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
