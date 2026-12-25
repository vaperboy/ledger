import SwiftUI
import GameCore
import Countries
import Simulation

struct BusinessResultsView: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    var engine: GameEngine
    var company: Company
    @State private var period: CompanyStatsPeriod = .month

    var body: some View {
        if let s = store.summary("businessResults.\(company.id).\(period.rawValue)", live: tabActive, { (e: GameEngine) -> BusinessResultsBox in
            BusinessResultsBox(value: BusinessResultsSummary.make(e, companyID: company.id, period: period))
        })?.value {
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                hero(s)
                if !s.warnings.isEmpty { warningsCard(s) }
                CompanyCostsCard(stats: s.stats, currency: s.currency, period: $period)
                resultsCard(s)
            }
        }
    }

    private func hero(_ s: BusinessResultsSummary) -> some View {
        let profit: Double = s.results.lastThirtyDays.estimatedProfit
        let tint: Color = profit > 0.5 ? MB.gain : (profit < -0.5 ? MB.loss : MB.inkSoft)
        let shown: String = MBMoneyFormat.parts(profit, currency: s.currency, signed: true, short: false).text
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Profit, last 30 days, estimated").mbText(.body, color: MB.inkSoft)
                Text(shown).mbText(.dashFigure, color: tint).lineLimit(1).minimumScaleFactor(0.5)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("business-results-profit")
            if s.days.count >= 2 {
                MBSparkline(points: s.days, tone: profit < 0 ? .loss : .gain, spoken: "Profit day by day", height: 72, tinted: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func resultsCard(_ s: BusinessResultsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Sales and estimated profit").mbText(.cardTitle, color: MB.ink)
            MBRowStack {
                periodRow("week", 0, "Last 7 days", s.results.lastSevenDays, s.currency)
                periodRow("month", 1, "Last 30 days", s.results.lastThirtyDays, s.currency)
                periodRow("year", 2, "This year", s.results.year, s.currency)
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

    private func periodRow(_ id: String, _ order: Int, _ title: String, _ f: BusinessResultFigures, _ cur: Currency) -> some View {
        MBRow(title: title, subtitle: "Sales " + cur.compact(f.sales), trailing: {
            VStack(alignment: .trailing, spacing: 0) {
                MBMoney(amount: f.estimatedProfit, currency: cur, role: .rowFigure, kind: .change, countsUp: true)
                Text("est. profit").mbText(.micro, color: MB.inkFaint)
            }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), sales \(cur.compact(f.sales)), estimated profit \(cur.change(f.estimatedProfit, compact: true))")
        .accessibilityIdentifier("business-results-" + id)
        .mbStagger(order)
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
}
