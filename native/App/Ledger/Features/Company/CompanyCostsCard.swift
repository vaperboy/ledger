import SwiftUI
import GameCore
import Countries
import Simulation

struct CompanyCostsCard: View {
    var stats: CompanyOverviewStats?
    var currency: Currency
    @Binding var period: CompanyStatsPeriod
    @State private var showAll = false

    private static let collapsed = 5

    static func offersMore(_ total: Int) -> Bool { total > collapsed + 1 }

    static func shownFolded(_ total: Int) -> Int { offersMore(total) ? collapsed : total }

    var body: some View {
        let lines: [ExpenseLine] = stats?.expenses ?? []
        let sales: Double = stats?.revenue ?? 0
        let top: Double = max(sales, lines.map { (l: ExpenseLine) -> Double in l.amount }.max() ?? 0, 1)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $period, items: CompanyStatsPeriod.allCases, title: { (p: CompanyStatsPeriod) -> String in p.rawValue }, style: .range, label: "Costs period")
            CostBar(title: "Sales", value: sales, fraction: sales / top, currency: currency)
            if lines.isEmpty {
                Text("No costs booked in this period yet").mbText(.caption, color: MB.inkSoft)
            } else {
                let first = Array(lines.prefix(Self.shownFolded(lines.count)))
                mbFold(showAll, outgoing: list(first, top), incoming: list(lines, top))
                if Self.offersMore(lines.count) {
                    Button(showAll ? "Show fewer" : "All \(lines.count) costs") { showAll.toggle() }
                        .buttonStyle(MBQuietButtonStyle())
                }
                MBRow(title: "All costs", trailing: {
                    MBMoney(amount: stats?.operatingExpenses ?? 0, currency: currency, role: .rowFigure, kind: .cost, countsUp: true)
                })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("business-costs")
    }

    private func list(_ lines: [ExpenseLine], _ top: Double) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { (n: Int, l: ExpenseLine) in
                CostBar(title: l.label, value: l.amount, fraction: l.amount / top, currency: currency)
                    .mbStagger(n)
            }
        }
    }
}

private struct CostBar: View {
    var title: String
    var value: Double
    var fraction: Double
    var currency: Currency
    @State private var settled = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: title, trailing: {
                MBRollingFigure(value: value, currency: currency, role: .rowFigure, kind: .amount, feedback: false)
            })
            GeometryReader { (geo: GeometryProxy) in
                Capsule().fill(MB.brass.opacity(0.7))
                    .frame(width: geo.size.width * (settled ? min(1, max(0, fraction)) : 0))
                    .mbGaugeSettle(settled ? fraction : 0)
            }
            .frame(height: 6)
            .mbFixedWell(radius: 3)
            .padding(.bottom, MB.Space.s)
        }
        .onAppear { settled = true }
    }
}
