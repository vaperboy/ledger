import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierDirectorySummary: ScreenSummary {
    struct Line: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var crest: MBArtKey
        var line: String
    }

    var companies: [Line]
    var hasRules: Bool

    @MainActor static func make(_ e: GameEngine) -> SupplierDirectorySummary {
        let live: [Company] = e.state.liveCompanies
        let hasRules: Bool = e.groupSupplierInputs().contains { e.groupSupplierRule(input: $0.id) != nil }
        let lines: [Line] = live.map { (c: Company) -> Line in
            var names: [String] = []
            for g in e.supplyLines(companyID: c.id) {
                for r in g.rows {
                    if let n = r.now, !names.contains(n.name) { names.append(n.name) }
                }
            }
            let text: String = names.isEmpty ? "No supplier chosen" : (names.count == 1 ? names[0] : "\(names[0]) and \(names.count - 1) more")
            return Line(id: c.id, name: c.name, crest: EmpireArt.company(c.id, in: e), line: text.tidyText)
        }
        return SupplierDirectorySummary(companies: lines, hasRules: hasRules)
    }
}

struct GroupSupplierDirectory: View {
    @Environment(GameStore.self) var store
    var embedded: Bool = false
    @State private var pending: PendingAction?
    @State private var wantsShared: Bool = false

    var body: some View {
        if let e = store.engine {
            let sum: SupplierDirectorySummary? = store.summary("supplierDirectory") { (g: GameEngine) -> SupplierDirectorySummary in SupplierDirectorySummary.make(g) }
            Group {
                if embedded {
                    VStack(spacing: MB.Space.gutter) { content(e, sum) }
                } else {
                    MBScroll { content(e, sum) }
                        .mbScreen(title: "Suppliers", showsBack: true)
                }
            }
            .mbConfirm($pending)
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ sum: SupplierDirectorySummary?) -> some View {
        if let sum {
            let sameForAll: Bool = sum.companies.count > 1 && (sum.hasRules || wantsShared)
            if sum.companies.isEmpty {
                MBEmptyState(drawing: .nothingYet, title: "No companies yet. Open a company and its suppliers show here.")
            } else {
                if sum.companies.count > 1 {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        MBSegmented(selection: Binding<Bool>(get: { sameForAll }, set: { (b: Bool) in choose(b, e, sum.hasRules) }),
                                    items: [true, false], title: { (b: Bool) -> String in b ? "Same for all" : "Per company" }, style: .tabs,
                                    label: "Supplier scope", identifier: { (b: Bool) -> String in b ? "group-supply-same" : "group-supply-each" })
                        Text(sameForAll ? "Same supplier for every company." : "Choose per company. Tap a company to pick its suppliers.")
                            .mbText(.caption, color: MB.inkSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Group {
                    if sameForAll {
                        GroupSupplierScope(pending: $pending, engine: e)
                    } else {
                        VStack(alignment: .leading, spacing: MB.Space.s) {
                            Text("Your companies").mbText(.cardTitle, color: MB.inkBright)
                            MBRowStack {
                                ForEach(sum.companies) { (c: SupplierDirectorySummary.Line) in companyRow(c) }
                            }
                            .padding(.horizontal, MB.Space.l)
                            .mbCard()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .id(sameForAll)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.15), value: sameForAll)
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

    private func companyRow(_ c: SupplierDirectorySummary.Line) -> some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.ops(c.id, OpsPart.supply.rawValue))
        } label: {
            MBRow(title: c.name.tidyText, subtitle: c.line, chevron: true, leading: { MBCrestWell(art: c.crest, size: .s44, label: c.name) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityHint("Opens this company's suppliers")
        .accessibilityIdentifier("group-supply-company-\(c.id)")
    }
}
