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

    var groups: [Group]

    @MainActor static func build(_ e: GameEngine, _ co: Company, market: SupplyMarketStore) -> SupplyPageSummary {
        let lines: [SupplyGroup] = e.supplyLines(companyID: co.id)
        let rows: [SupplyRow] = lines.flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }
        let inputs: [SupplierInput] = e.supplierInputs(companyID: co.id)
        let groups: [Group] = lines.map { (g: SupplyGroup) -> Group in
            Group(id: g.id, name: g.name, facts: g.rows.compactMap { (r: SupplyRow) -> SupplierFacts? in
                SupplierFacts.make(e, co, .line(r.id), market: market, rows: rows, inputs: inputs)
            })
        }
        return SupplyPageSummary(groups: groups)
    }
}

struct CompanySupply: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var engine: GameEngine
    var company: Company

    var body: some View {
        let summary: SupplyPageSummary? = store.summary("supply.\(company.id).\(market.revision)") { (e: GameEngine) -> SupplyPageSummary in
            SupplyPageSummary.build(e, company, market: market)
        }
        let firstID: String? = summary?.groups.first?.facts.first?.id
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let summary {
                ForEach(summary.groups) { (g: SupplyPageSummary.Group) in
                    SupplyPageSummary.section(g.name, g.facts) { (f: SupplierFacts) in supplierRow(f, first: f.id == firstID) }
                }
                if summary.groups.isEmpty {
                    MBEmptyState(drawing: .emptySupply, title: "Nothing to supply yet. Add a product or service and its suppliers show here.")
                        .mbCard()
                        .accessibilityIdentifier("empty-supply")
                }
            }
        }
        .task { market.sync(store) }
        .onChange(of: store.engine?.state.week) { _, _ in market.sync(store) }
    }

    private func supplierRow(_ f: SupplierFacts, first: Bool) -> some View {
        SupplierListRow(facts: f, identifier: "supplier-row-" + f.id) { store.push(.supplier(company.id, f.subject.id)) }
            .coachAnchor(.supplierRow, enabled: first)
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
