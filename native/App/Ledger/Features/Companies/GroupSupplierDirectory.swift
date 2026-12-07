import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierDirectorySummary: ScreenSummary {
    struct Need: Equatable, Sendable, Identifiable {
        var id: String
        var lineID: String
        var title: String
        var now: String?
        var waiting: Bool
        var offered: Int
    }

    struct Line: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var crest: MBArtKey
        var needs: [Need]
    }

    var companies: [Line]
    var hasRules: Bool

    @MainActor static func make(_ e: GameEngine, market: SupplyMarketStore) -> SupplierDirectorySummary {
        let hasRules: Bool = e.groupSupplierInputs().contains { e.groupSupplierRule(input: $0.id) != nil }
        let today: Int = SupplyMarketStore.today(e)
        let lines: [Line] = e.state.liveCompanies.map { (c: Company) -> Line in
            let open: [SupplyOffers.Offer] = e.supplyOffers(companyID: c.id).filter { (o: SupplyOffers.Offer) -> Bool in o.isOpen }
            let needs: [Need] = e.supplyLines(companyID: c.id).flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }
                .filter { (r: SupplyRow) -> Bool in r.governed == nil && r.isGoods }
                .map { (r: SupplyRow) -> Need in
                    let offered: Int = market.service.listings(lineID: r.id).filter { (l: SupplyListing) -> Bool in
                        !l.paused && l.stopsDay == nil && e.playerSupplyAllowed(companyID: c.id, listing: l) && e.playerSupplyFit(companyID: c.id, listing: l, today: today) != .cannot
                    }.count
                    let now: String? = r.now.flatMap { (o: SupplyOfferRow) -> String? in o.isNone ? nil : o.name }
                    return Need(id: "\(c.id).\(r.id)", lineID: r.id, title: r.title, now: now,
                                waiting: open.contains { (o: SupplyOffers.Offer) -> Bool in o.lineID == r.id }, offered: offered)
                }
            return Line(id: c.id, name: c.name, crest: EmpireArt.company(c.id, in: e), needs: needs)
        }
        return SupplierDirectorySummary(companies: lines, hasRules: hasRules)
    }
}

struct GroupSupplierDirectory: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var embedded: Bool = false
    @State private var pending: PendingAction?
    @State private var wantsShared: Bool = false

    var body: some View {
        if let e = store.engine {
            let sum: SupplierDirectorySummary? = store.summary("supplierDirectory.\(market.revision)") { (g: GameEngine) -> SupplierDirectorySummary in SupplierDirectorySummary.make(g, market: market) }
            Group {
                if embedded {
                    VStack(spacing: MB.Space.gutter) { content(e, sum) }
                } else {
                    MBScroll { content(e, sum) }
                        .mbScreen(title: "Suppliers", showsBack: true)
                }
            }
            .mbConfirm($pending)
            .task { market.sync(store) }
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ sum: SupplierDirectorySummary?) -> some View {
        if let sum {
            let sameForAll: Bool = sum.companies.count > 1 && (sum.hasRules || wantsShared)
            if sum.companies.isEmpty {
                MBEmptyState.nothingYet(title: "No companies yet. Open a company and its suppliers show here.")
            } else {
                if sum.companies.count > 1 {
                    MBSegmented(selection: Binding<Bool>(get: { sameForAll }, set: { (b: Bool) in choose(b, e, sum.hasRules) }),
                                items: [true, false], title: { (b: Bool) -> String in b ? "Same for all" : "Per company" }, style: .tabs,
                                label: "Supplier scope", identifier: { (b: Bool) -> String in b ? "group-supply-same" : "group-supply-each" })
                }
                Group {
                    if sameForAll {
                        GroupSupplierScope(pending: $pending, engine: e)
                    } else {
                        ForEach(sum.companies) { (c: SupplierDirectorySummary.Line) in companyCard(c) }
                    }
                }
                .id(sameForAll)
                .transition(.opacity)
                .animation(MBMotion.fade, value: sameForAll)
            }
        }
    }

    private func choose(_ same: Bool, _ e: GameEngine, _ hasRules: Bool) {
        MBHaptics.play(.tick)
        if same { wantsShared = true; return }
        wantsShared = false
        if !hasRules { return }
        pending = PendingAction(title: "Let each company choose?", message: "The shared suppliers are released. Companies keep what they have now.", button: "Release") {
            for i in e.groupSupplierInputs() where e.groupSupplierRule(input: i.id) != nil {
                _ = store.act { $0.releaseGroupSupplier(input: i.id) }
            }
            MBHaptics.play(.outcomeGood)
        }
    }

    private func companyCard(_ c: SupplierDirectorySummary.Line) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBRow(title: c.name, subtitle: c.needs.isEmpty ? "Buys nothing from suppliers" : "\(c.needs.count) \(c.needs.count == 1 ? "product" : "products") to supply",
                  leading: { MBCrestWell(art: c.crest, size: .s44, label: c.name) })
            ForEach(c.needs) { (n: SupplierDirectorySummary.Need) in
                MBHairline()
                need(c, n)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group-supply-company-\(c.id)")
    }

    private func need(_ c: SupplierDirectorySummary.Line, _ n: SupplierDirectorySummary.Need) -> some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.supplier(c.id, SupplierSubject.line(n.lineID).id))
        } label: {
            MBRow(title: n.title, subtitle: subtitle(n), chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("group-supply-line-\(n.id)")
    }

    private func subtitle(_ n: SupplierDirectorySummary.Need) -> String {
        if let now = n.now { return now }
        if n.waiting { return "Offer sent \u{00B7} waiting for an answer" }
        if n.offered == 0 { return "No supplier yet \u{00B7} open market price" }
        return "No supplier yet \u{00B7} \(n.offered) \(n.offered == 1 ? "supplier" : "suppliers") to ask"
    }
}
