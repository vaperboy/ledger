import SwiftUI
import GameCore
import Countries
import Simulation

struct BusinessResultsView: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var period: CompanyStatsPeriod = .year

    var body: some View {
        if let s = store.summary("businessResults.\(company.id).\(period.rawValue)", { (e: GameEngine) -> BusinessResultsBox in
            BusinessResultsBox(value: BusinessResultsSummary.make(e, companyID: company.id, period: period))
        })?.value {
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                resultsCard(s)
                if !s.warnings.isEmpty { warningsCard(s) }
                CompanyCostsCard(stats: s.stats, currency: s.currency, period: $period)
                if s.recordCount > 0 { recordsRow(s) }
                CompanyLabourCard(engine: engine, company: company)
            }
        }
    }

    private func resultsCard(_ s: BusinessResultsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Sales and estimated profit").mbText(.cardTitle, color: MB.ink)
            MBRowStack {
                periodRow("week", "This week", s.results.week, s.currency)
                periodRow("month", "This month", s.results.month, s.currency)
                periodRow("year", "This year", s.results.year, s.currency)
            }
            Text("The profit is an estimate from the sales and costs of this business. Your money is in your account, in the Bank.")
                .mbText(.caption, color: MB.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("business-results")
    }

    private func periodRow(_ id: String, _ title: String, _ f: BusinessResultFigures, _ cur: Currency) -> some View {
        MBRow(title: title, subtitle: "Sales " + cur.short(f.sales), trailing: {
            VStack(alignment: .trailing, spacing: 0) {
                MBMoney(amount: f.estimatedProfit, currency: cur, role: .rowFigure, kind: .change)
                Text("est. profit").mbText(.micro, color: MB.inkFaint)
            }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), sales \(cur.short(f.sales)), estimated profit \(cur.short(f.estimatedProfit, signed: true))")
        .accessibilityIdentifier("business-results-" + id)
    }

    private func warningsCard(_ s: BusinessResultsSummary) -> some View {
        let worst: Color = s.warnings.contains { $0.tone == .loss } ? MB.loss : MB.caution
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Capsule().fill(worst).frame(height: 2)
            MBRowStack {
                ForEach(Array(s.warnings.enumerated()), id: \.offset) { (_: Int, w: BusinessResultsSummary.Warning) in
                    MBRow(title: w.text, leading: { MBIconView(w.tone == .info ? .info : .warning, size: MB.Icon.s, color: tint(w.tone)) }, trailing: { EmptyView() })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("business-results-warnings")
    }

    private func tint(_ t: BusinessResultsSummary.Warning.Tone) -> Color {
        switch t {
        case .loss: return MB.loss
        case .caution: return MB.caution
        case .info: return MB.inkSoft
        }
    }

    private func recordsRow(_ s: BusinessResultsSummary) -> some View {
        NavigationLink {
            ScrollView { CompanySupplierRecords(companyID: company.id).padding(.horizontal, MB.Space.page).padding(.top, MB.Space.m) }
                .scrollIndicators(.hidden)
                .mbScreen(title: "Supplier records", subtitle: company.name)
        } label: {
            MBRow(title: "Supplier records", subtitle: s.recordCount == 1 ? "1 supplier" : "\(s.recordCount) suppliers", chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .frame(maxWidth: .infinity)
        .mbCard()
        .accessibilityIdentifier("business-results-records")
    }
}
