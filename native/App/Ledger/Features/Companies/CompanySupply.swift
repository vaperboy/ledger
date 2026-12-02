import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation
import Events

struct SupplyPageSummary: ScreenSummary {
    struct Group: Equatable, Identifiable {
        var id: String
        var name: String
        var facts: [SupplierFacts]
    }

    var items: [SupplierFacts]
    var groups: [Group]
    var ships: [InTransitSection.Ship]
    var canOrder: Bool

    @MainActor static func build(_ e: GameEngine, _ co: Company, market: SupplyMarketStore) -> SupplyPageSummary {
        let lines: [SupplyGroup] = e.supplyLines(companyID: co.id)
        let rows: [SupplyRow] = lines.flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }
        let inputs: [SupplierInput] = e.supplierInputs(companyID: co.id)
        let items: [SupplierFacts] = e.salesItems(companyID: co.id).compactMap { (it: SalesItem) -> SupplierFacts? in
            SupplierFacts.make(e, co, .item(it.id), market: market)
        }
        let groups: [Group] = lines.map { (g: SupplyGroup) -> Group in
            Group(id: g.id, name: g.name, facts: g.rows.compactMap { (r: SupplyRow) -> SupplierFacts? in
                SupplierFacts.make(e, co, .line(r.id), market: market, rows: rows, inputs: inputs)
            })
        }
        let cur: Currency = e.currency(for: co)
        let ships: [InTransitSection.Ship] = e.shipmentsOnTheWay(companyID: co.id).map { (r: Shipments.Row) -> InTransitSection.Ship in
            InTransitSection.Ship(row: r, goods: cur.tidyShort(r.goods))
        }
        return SupplyPageSummary(items: items, groups: groups, ships: ships, canOrder: e.stockOrderBasis(companyID: co.id) != nil)
    }
}

struct CompanySupply: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var engine: GameEngine
    var company: Company
    @State private var ordering = false

    var body: some View {
        let summary: SupplyPageSummary? = store.summary("supply.\(company.id).\(market.revision)") { (e: GameEngine) -> SupplyPageSummary in
            SupplyPageSummary.build(e, company, market: market)
        }
        let firstID: String? = summary?.items.first?.id ?? summary?.groups.first?.facts.first?.id
        VStack(alignment: .leading, spacing: MB.Space.l) {
            yourSupply()
            if let summary {
                if !summary.items.isEmpty {
                    SupplyPageSummary.section("Items", summary.items) { (f: SupplierFacts) in supplierRow(f, first: f.id == firstID) }
                }
                ForEach(summary.groups) { (g: SupplyPageSummary.Group) in
                    SupplyPageSummary.section(g.name, g.facts) { (f: SupplierFacts) in supplierRow(f, first: f.id == firstID) }
                }
                if summary.items.isEmpty && summary.groups.isEmpty {
                    MBEmptyState(drawing: .emptySupply, title: "Nothing to supply yet. Add a product or service and its suppliers show here.")
                        .mbCard()
                        .accessibilityIdentifier("empty-supply")
                }
                InTransitSection(rows: summary.ships)
                if summary.canOrder {
                    Button("Order stock once") { ordering = true }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("suppliers-order")
                }
            }
        }
        .mbSheet(isPresented: $ordering, title: "Order stock", detent: .full) {
            StockOrderPopup(companyID: company.id, onDone: { ordering = false }).environment(store)
        }
        .task { market.sync(store) }
        .onChange(of: store.engine?.state.week) { _, _ in market.sync(store) }
    }

    private func supplierRow(_ f: SupplierFacts, first: Bool) -> some View {
        SupplierListRow(facts: f, identifier: "supplier-row-" + f.id) { store.push(.supplier(company.id, f.subject.id)) }
            .coachAnchor(.supplierRow, enabled: first)
    }

    @ViewBuilder private func yourSupply() -> some View {
        let lines: [String] = SupplyMarketCatalogue.supplies[company.type] ?? []
        let mine: [SupplyListing] = lines.flatMap { (line: String) -> [SupplyListing] in
            market.service.listings(lineID: line).filter { (l: SupplyListing) -> Bool in l.companyID == company.id }
        }
        if !mine.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("You supply").mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                ForEach(mine) { (l: SupplyListing) in
                    VStack(alignment: .leading, spacing: 0) {
                        MBRow(title: l.lineName.tidyText, subtitle: l.companyName.tidyText, leading: {
                            SupplierLogo(logoID: l.logoID, name: l.companyName)
                        }, trailing: {
                            MBStatusPill(text: l.paused ? "Paused" : "Open for orders", state: l.paused ? .tight : .ok)
                        })
                        SupplierFact(label: "Price", value: SupplyMarketWords.price(l.priceTier))
                        SupplierFact(label: "Capacity", value: "\(SupplyGuards.effectiveCapacity(l)) units a week")
                        SupplierFact(label: "Lead time", value: SupplyMarketWords.lead(l.leadDays))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }
}

extension SupplyPageSummary {
    @ViewBuilder static func section<Row: View>(_ title: String, _ facts: [SupplierFacts], @ViewBuilder row: @escaping (SupplierFacts) -> Row) -> some View {
        SupplySection(title: title) {
            ForEach(Array(facts.enumerated()), id: \.element.id) { (n: Int, f: SupplierFacts) in
                if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                row(f)
            }
        }
    }
}
