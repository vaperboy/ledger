import SwiftUI

struct StatsInsightsCards: View {
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    let summary: InsightsSummary
    let isPro: Bool

    var body: some View {
        if isPro {
            netWorth
            companies
            runway
        } else {
            ForEach(["Net worth over time", "Company value, last 30 days", "Cash runway"], id: \.self) { (title: String) in
                MBLockedCard(title: title, requirement: "Part of Magnate Pro", progress: nil, progressText: nil,
                             onTap: { ent.paywall = PaywallRequest(title: "Insights") }) { Color.clear.frame(height: 96) }
                    .accessibilityIdentifier("insights-locked")
            }
        }
    }

    private func direction(_ v: Double) -> MBPill.Direction { v > 0 ? .up : (v < 0 ? .down : .flat) }

    private var netWorth: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Net worth over time").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                if summary.series365.count >= 2 {
                    MBPill(text: store.compact(abs(summary.change365)), direction: direction(summary.change365))
                }
            }
            MBGlowChart(points: summary.series365, range: .year, labels: ["", "", "", ""], valueLabels: ["", "", "", ""])
                .frame(height: MBGlowChart.height)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("insights-networth")
    }

    private var companies: some View {
        let top: Double = max(1, summary.moves.map { (m: InsightsSummary.Move) -> Double in abs(m.amount) }.max() ?? 1)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Company value, last 30 days").mbText(.cardTitle, color: MB.ink)
            if summary.moves.isEmpty {
                Text("No company history yet.").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(summary.moves) { (m: InsightsSummary.Move) in
                VStack(spacing: 0) {
                    MBRow(title: m.name, trailing: {
                        MBPill(text: store.compact(abs(m.amount)), direction: direction(m.amount))
                    })
                    bar(m, top: top)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("insights-companies")
    }

    private func bar(_ m: InsightsSummary.Move, top: Double) -> some View {
        Capsule()
            .fill(m.amount >= 0 ? MB.brassHi : MB.loss)
            .frame(height: 4)
            .scaleEffect(x: max(0.01, min(1, abs(m.amount) / top)), y: 1, anchor: .leading)
            .accessibilityHidden(true)
    }

    private var runway: some View {
        let days: Int? = summary.runwayDays
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Cash runway").mbText(.cardTitle, color: MB.ink)
            Text(days.map { (d: Int) -> String in "\(d.countText("day")) of cash" } ?? "Cash is holding steady")
                .mbText(.cardFigure, color: (days ?? 99) < 30 ? MB.caution : MB.inkBright)
            MBSparkline(points: summary.cash, tone: .neutral, spoken: "Cash over the last 30 days")
                .frame(width: 120, height: 40)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("insights-runway")
    }
}
