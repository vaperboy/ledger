import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanySuppliers: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var opened: SupplierNeedRoute?

    var body: some View {
        let rows: [SupplierGoodRow] = SupplierListModel.missingFirst(engine.supplierGoods(companyID: company.id))
        if rows.isEmpty {
            MBEmptyState(drawing: .emptySupply, title: "This business does not need a supplier.")
                .mbCard()
                .accessibilityIdentifier("empty-supply")
        } else {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                header(rows.filter { (r: SupplierGoodRow) -> Bool in !r.isCovered })
                MBRowStack {
                    ForEach(rows) { (row: SupplierGoodRow) in line(row) }
                }
                MBRowStack {
                    NavigationLink { WarehouseScreen().environment(\.mbCompanyBackdrop, nil).environment(\.mbPlaceGround, nil).environment(\.mbPlaceLook, nil) } label: { MBRow(title: "Harbour warehouse", subtitle: "Cheaper imports for all your companies", chevron: true) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("suppliers-warehouse")
                    NavigationLink { SupplyDealsScreen() } label: { MBRow(title: "Supply deals", subtitle: "Between players, \(SupplyDealWords.every.lowercased())", chevron: true) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("suppliers-deals")
                }
                CompanyVansCard(companyID: company.id)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .navigationDestination(item: $opened) { (r: SupplierNeedRoute) in SupplierListScreen(companyID: company.id, need: r).modifier(CompanyColours(companyID: company.id)) }
        }
    }

    private func header(_ missing: [SupplierGoodRow]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(SupplierListModel.headline(missing.map(\.name))).mbText(.pageTitle)
            if !missing.isEmpty {
                Text("Everything else arrives by itself.").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .coachAnchor(.supplierList, enabled: store.tutorialStep == .suppliers)
    }

    private func line(_ row: SupplierGoodRow) -> some View {
        Button { opened = SupplierNeedRoute(good: row.good.rawValue) } label: {
            VStack(alignment: .leading, spacing: 0) {
                MBRow(title: row.name, subtitle: SupplierListModel.needLine(row), chevron: true, leading: {
                    SupplierGoodPicture(good: row.good, name: row.name)
                }, trailing: {
                    if !row.isCovered {
                        MBStatusPill(text: "Choose", state: .bad)
                    } else if let c = row.contracts.first {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            Text(c.isOwn ? "At cost" : MBMoneyFormat.price(c.priceAfterGroup, engine.currency(for: company)).text).mbText(.rowFigure, color: MB.ink)
                            if !c.isOwn { Text(SupplierListModel.perUnit(row.unitName)).mbText(.caption, color: MB.inkSoft) }
                        }
                    }
                })
                MBProgressBar(fraction: SupplierListModel.bar(row), tint: row.isCovered ? MB.gain : MB.caution)
                    .padding(.leading, MBRowMetrics.separatorInset)
                    .padding(.bottom, MB.Space.s)
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityHint("Shows the suppliers for this need")
        .accessibilityIdentifier("suppliers-choose-\(row.good.rawValue)")
    }
}
