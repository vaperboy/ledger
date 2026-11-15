import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

// Every supplier the group's companies use, in the same groups, rows and supplier screen as each company's own list.
struct GroupSupplierDirectory: View {
    @EnvironmentObject var store: GameStore
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var embedded: Bool = false
    @State private var query: String = ""

    fileprivate struct Entry: Identifiable {
        var companyID: Int
        var facts: SupplierFacts
        var weeklyHome: Double?
        var beforeHome: Double?
        var id: String { "\(companyID):" + facts.id }
    }

    fileprivate struct DirectoryGroup: Identifiable {
        var id: String { name }
        var name: String
        var entries: [Entry]
    }

    var body: some View {
        if let e = store.engine {
            let groups: [DirectoryGroup] = Self.groups(e, market: market)
            Group {
                if embedded {
                    VStack(alignment: .leading, spacing: Theme.Space.xl) { list(groups, e) }
                } else {
                    ScrollScreen(spacing: Theme.Space.xl) { list(groups, e) }
                }
            }
            .task { market.sync(store) }
        }
    }

    // Keeps the entries whose product, supplier, company or owner contains every word searched for.
    private func filtered(_ groups: [DirectoryGroup]) -> [DirectoryGroup] {
        let words: [String] = query.lowercased().split(separator: " ").map { (w: Substring) -> String in String(w) }
        if words.isEmpty { return groups }
        return groups.compactMap { (g: DirectoryGroup) -> DirectoryGroup? in
            let kept: [Entry] = g.entries.filter { (en: Entry) -> Bool in
                let f: SupplierFacts = en.facts
                let text: String = [f.what, f.kind, f.supplier, f.ownerName, f.company?.trade ?? "", f.company?.city ?? ""].joined(separator: " ").lowercased()
                return words.allSatisfy { (w: String) -> Bool in text.contains(w) }
            }
            return kept.isEmpty ? nil : DirectoryGroup(name: g.name, entries: kept)
        }
    }

    @ViewBuilder private func list(_ all: [DirectoryGroup], _ e: GameEngine) -> some View {
        let groups: [DirectoryGroup] = filtered(all)
        if !all.isEmpty {
            AcctSearchField(text: $query, prompt: "Search name, company or product", identifier: "group-supply-search")
        }
        if !all.isEmpty && groups.isEmpty {
            Text("No supplier matches that search.").textStyle(.caption, tint: Theme.inkSoft)
        } else if groups.isEmpty {
            EmptyState(glyph: Glyph.suppliers, title: "Nothing bought from suppliers yet",
                       message: "What your open companies buy shows here, grouped like each company's own supplier list.")
        } else {
            ForEach(groups) { (g: DirectoryGroup) in
                SupplySection(title: g.name) {
                    ForEach(Array(g.entries.enumerated()), id: \.element.id) { (n: Int, en: Entry) in
                        if n > 0 { RowRule(inset: 0) }
                        SupplierListRow(facts: en.facts, identifier: "group-supply-" + en.id) {
                            store.push(.supplier(en.companyID, en.facts.subject.id))
                        }
                    }
                }
            }
        }
    }

    // Built with the company screen's own facts, so the rows read and behave the same.
    @MainActor fileprivate static func groups(_ e: GameEngine, market: SupplyMarketStore) -> [DirectoryGroup] {
        let home: Currency = e.homeCurrency
        var byGroup: [String: [Entry]] = [:]
        var names: [String] = SupplyCatalogue.groups
        for co in e.state.liveCompanies {
            let cur: Currency = e.currency(for: co)
            let scale: Double = home.rate > 0 ? cur.rate / home.rate : 1
            let lines: [SupplyGroup] = e.supplyLines(companyID: co.id)
            let rows: [SupplyRow] = lines.flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }
            let inputs: [SupplierInput] = e.supplierInputs(companyID: co.id)
            for g in lines {
                if !names.contains(g.name) { names.append(g.name) }
                for r in g.rows {
                    guard var f = SupplierFacts.make(e, co, .line(r.id), market: market, rows: rows, inputs: inputs) else { continue }
                    f.what = f.what + " \u{00B7} " + co.name
                    byGroup[g.name, default: []].append(Entry(companyID: co.id, facts: f, weeklyHome: r.weekly.map { $0 * scale },
                                                              beforeHome: r.weeklyBefore.map { $0 * scale }))
                }
            }
        }
        return names.compactMap { (n: String) -> DirectoryGroup? in
            guard let list = byGroup[n], !list.isEmpty else { return nil }
            return DirectoryGroup(name: n, entries: list)
        }
    }
}
