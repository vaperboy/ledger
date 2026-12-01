import SwiftUI
import GameCore
import Countries
import Simulation

struct CompanyCostsCard: View {
    var summary: FinancesSummary
    var currency: Currency
    @Binding var period: CompanyStatsPeriod
    @State private var showAll = false

    private static let collapsed = 5

    var body: some View {
        let lines: [ExpenseLine] = summary.stats?.expenses ?? []
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $period, items: CompanyStatsPeriod.allCases, title: { (p: CompanyStatsPeriod) -> String in p.rawValue }, style: .range, label: "Costs period")
            MBMoney(amount: summary.stats?.operatingExpenses ?? 0, currency: currency, role: .bigFigure, kind: .cost)
            if lines.isEmpty {
                Text("No costs booked in this period yet").mbText(.caption, color: MB.inkSoft)
            } else {
                let top = Array(lines.prefix(Self.collapsed))
                mbFold(showAll, outgoing: list(top, 0), incoming: list(lines, 0))
                if lines.count > Self.collapsed {
                    Button(showAll ? "Show fewer" : "All \(lines.count) costs") { showAll.toggle() }
                        .buttonStyle(MBQuietButtonStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("finances-costs")
    }

    private func list(_ lines: [ExpenseLine], _ offset: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { (n: Int, l: ExpenseLine) in
                CostLine(line: l, currency: currency)
                    .mbStagger(n + offset)
            }
        }
    }
}

private struct CostLine: View {
    var line: ExpenseLine
    var currency: Currency
    @State private var settled = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: line.label, trailing: {
                MBRollingFigure(value: -line.amount, currency: currency, role: .rowFigure, kind: .change, feedback: false)
            })
            GeometryReader { (geo: GeometryProxy) in
                Capsule().fill(MB.brass.opacity(0.7))
                    .frame(width: geo.size.width * (settled ? min(1, max(0, line.share)) : 0))
                    .mbGaugeSettle(settled ? line.share : 0)
            }
            .frame(height: 6)
            .mbWell(radius: 3)
            .padding(.bottom, MB.Space.s)
        }
        .onAppear { settled = true }
    }
}

struct CompanyLegalCard: View {
    var summary: FinancesSummary
    var currency: Currency
    var company: Company

    private struct Line: Identifiable {
        var id: String { label }
        var label: String
        var value: String
        var sub: String? = nil
        var tint: Color = MB.inkSoft
    }

    var body: some View {
        if let s = summary.stats {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Company record").mbText(.cardTitle, color: MB.ink)
                MBRowStack {
                    ForEach(lines(s)) { (r: Line) in
                        MBRow(title: r.label, subtitle: r.sub, trailing: { Text(r.value).mbText(.body, color: r.tint).multilineTextAlignment(.trailing) })
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("finances-legal")
        }
    }

    private func lines(_ s: CompanyOverviewStats) -> [Line] {
        var rows: [Line] = []
        if let f = s.localName { rows.append(Line(label: "Name in \(f.city)", value: f.word, sub: f.note)) }
        if s.taxBooked > 0.5 { rows.append(Line(label: "Company tax booked", value: currency.tidyShort(s.taxBooked), sub: "not in the profit above")) }
        if s.guaranteedLoans > 0.5 { rows.append(Line(label: "Loans you guarantee", value: currency.tidyShort(s.guaranteedLoans), sub: "you pay these if the company cannot")) }
        if !s.otherShareholders.isEmpty { rows.append(Line(label: "Other shareholders", value: s.otherShareholders.joined(separator: ", "))) }
        if let since = s.incorporatedSince { rows.append(Line(label: "Registered since", value: since)) }
        if s.shareCapital > 0.5 {
            rows.append(Line(label: "Share capital", value: currency.tidyShort(s.shareCapital), sub: s.shareCount.map { String(Int($0)) + " shares" }))
        }
        rows.append(Line(label: "Equity (assets less debts)", value: currency.tidyShort(s.equity), tint: s.equity < 0 ? MB.loss : MB.inkSoft))
        if !summary.ownsAll { rows.append(Line(label: "Estimated value", value: currency.tidyShort(s.estimatedValue), sub: "not cash")) }
        return rows
    }
}
