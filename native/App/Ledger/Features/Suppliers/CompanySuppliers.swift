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
            if let outlook, !outlook.lines.isEmpty {
                header(outlook)
                VStack(spacing: 0) {
                    ForEach(outlook.lines) { (l: SupplyLine) in
                        MBHairline()
                        line(l, byHand: outlook.byHand)
                    }
                }
                if !outlook.short.isEmpty { order(outlook) }
            } else {
                MBEmptyState(drawing: .emptySupply, title: "This business buys no goods.")
                    .accessibilityIdentifier("empty-supply")
            }
            NavigationLink { SuppliesMoreScreen(companyID: company.id, hours: hours) } label: {
                MBMoreLine(detail: hours.isEmpty ? "Warehouse, deals, vans, feedback" : "Bought-in help, warehouse, deals, vans, feedback")
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("suppliers-more")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .navigationDestination(item: $opened) { (r: SupplierNeedRoute) in SupplierListScreen(companyID: company.id, need: r).modifier(CompanyColours(companyID: company.id)) }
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

    private func line(_ l: SupplyLine, byHand: Bool) -> some View {
        Button { opened = SupplierNeedRoute(good: l.good.rawValue) } label: {
            MBRow(title: l.name, subtitle: from(l), chevron: true, leading: {
                SupplierGoodPicture(good: l.good, name: l.name)
            }, trailing: {
                if l.sellerName == nil {
                    MBStatusPill(text: "Choose", state: .bad)
                } else if l.onTheWay > 0 && byHand {
                    figure("On the way", SupplyWords.when(l.arrivesInDays ?? 1), tone: MB.gain)
                } else {
                    figure(l.runsOutInDays == 0 ? "Today" : SupplyWords.left(l.runsOutInDays), l.isShort ? "runs out" : "left", tone: l.isShort ? MB.caution : MB.gain)
                }
            })
        }
        .buttonStyle(MBPressStyle())
        .accessibilityHint("Shows the sellers")
        .accessibilityIdentifier("suppliers-choose-\(l.good.rawValue)")
    }

    private func from(_ l: SupplyLine) -> String {
        guard let seller = l.sellerName else { return "Choose a seller" }
        return l.sellerID == nil ? "From your own production" : "From " + seller
    }

    private func figure(_ value: String, _ label: String, tone: Color) -> some View {
        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
            Text(value).mbText(.rowFigure, color: tone).lineLimit(1)
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
        }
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
                        Text("Bought-in help").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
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
                    NavigationLink { WarehouseScreen().environment(\.mbCompanyBackdrop, nil).environment(\.mbPlaceGround, nil).environment(\.mbPlaceLook, nil) } label: { MBRow(title: "Harbour warehouse", subtitle: "Cheaper imports for all your companies", chevron: true) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("suppliers-warehouse")
                    NavigationLink { SupplyDealsScreen() } label: { MBRow(title: "Deals with players", subtitle: "Sent \(SupplyDealWords.every.lowercased())", chevron: true) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("suppliers-deals")
                }
                CompanyVansCard(companyID: companyID)
                MBFeedbackRow(place: "Supplies")
            }
            .padding(.bottom, MB.Space.l)
        }
        .accessibilityIdentifier("supplies-more")
        .mbScreen(title: "More", subtitle: "Supplies")
        .environment(\.mbFeedbackBelow, true)
    }
}
