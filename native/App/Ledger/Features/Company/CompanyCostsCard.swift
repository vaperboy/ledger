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

    var body: some View {
        let lines: [ExpenseLine] = stats?.expenses ?? []
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $period, items: CompanyStatsPeriod.allCases, title: { (p: CompanyStatsPeriod) -> String in p.rawValue }, style: .range, label: "Costs period")
            MBMoney(amount: stats?.operatingExpenses ?? 0, currency: currency, role: .bigFigure, kind: .cost, countsUp: true)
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
        .accessibilityIdentifier("business-costs")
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
            .mbFixedWell(radius: 3)
            .padding(.bottom, MB.Space.s)
        }
        .onAppear { settled = true }
    }
}
