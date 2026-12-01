import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

// The group's suppliers on one screen: a choice between one shared supplier for every company or a pick per company,
// and under "per company" a plain row for each of your companies that opens its supplier list.
struct GroupSupplierDirectory: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.outsidePalette) private var P
    var embedded: Bool = false
    @State private var pending: PendingAction?
    @State private var wantsShared: Bool = false

    var body: some View {
        if let e = store.engine {
            Group {
                if embedded {
                    VStack(alignment: .leading, spacing: Theme.Space.l) { content(e) }
                } else {
                    ScrollScreen(spacing: Theme.Space.l) { content(e) }
                }
            }
            .confirmAction($pending)
        }
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let live: [Company] = e.state.liveCompanies
        let hasRules: Bool = e.groupSupplierInputs().contains { e.groupSupplierRule(input: $0.id) != nil }
        let sameForAll: Bool = live.count > 1 && (hasRules || wantsShared)
        if live.isEmpty {
            EmptyState(glyph: Glyph.suppliers, title: "No companies yet", message: "Open a company and its suppliers show here.")
        } else {
            if live.count > 1 {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    SegmentedPill(items: [true, false], title: { (b: Bool) -> String in b ? "Same for all" : "Per company" },
                                  selection: Binding<Bool>(get: { sameForAll }, set: { (b: Bool) in choose(b, e, hasRules) }),
                                  identifier: { (b: Bool) -> String in b ? "group-supply-same" : "group-supply-each" })
                    Text(sameForAll ? "Same supplier for every company." : "Choose per company. Tap a company to pick its suppliers.")
                        .textStyle(.caption, tint: P.inkSoft)
                }
            }
            if sameForAll {
                GroupSupplierScope(pending: $pending, engine: e)
            } else {
                SupplySection(title: "Your companies") {
                    ForEach(Array(live.enumerated()), id: \.element.id) { (n: Int, c: Company) in
                        if n > 0 { RowRule(inset: 0) }
                        companyRow(e, c)
                    }
                }
            }
        }
    }

    // Moving to "per company" while a shared supplier is set asks first, then lets every company choose its own again.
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

    // Who supplies this company now: the first supplier by name, and how many more.
    private func summary(_ e: GameEngine, _ c: Company) -> String {
        var names: [String] = []
        for g in e.supplyLines(companyID: c.id) {
            for r in g.rows {
                if let n = r.now, !names.contains(n.name) { names.append(n.name) }
            }
        }
        if names.isEmpty { return "No supplier chosen" }
        return names.count == 1 ? names[0] : "\(names[0]) and \(names.count - 1) more"
    }

    private func companyRow(_ e: GameEngine, _ c: Company) -> some View {
        let look: SupplierCompany = SupplierCompany(name: c.name, logoID: e.companyLogoID(companyID: c.id), backdropID: e.companyBackdrop(companyID: c.id))
        return Button {
            MBHaptics.play(.tick)
            store.push(.ops(c.id, OpsPart.supply.rawValue))
        } label: {
            HStack(alignment: .center, spacing: Theme.Space.m) {
                SupplierTile(company: look, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.name.tidyText).textStyle(.headline).lineLimit(1)
                    Text(summary(e, c).tidyText).textStyle(.caption, tint: P.inkSoft).lineLimit(1)
                }
                Spacer(minLength: Theme.Space.s)
                LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: P.inkFaint)
            }
            .padding(.vertical, Theme.Space.s)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(AcctPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this company's suppliers")
        .accessibilityIdentifier("group-supply-company-\(c.id)")
    }
}
