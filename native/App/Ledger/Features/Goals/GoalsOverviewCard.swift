import SwiftUI

struct GoalsOverviewCard: View {
    let summary: GoalsSummary

    var body: some View {
        MBCardSection(title: "Level \(summary.level.level)", trailing: {
            Text(summary.rank.title).mbText(.caption, color: MB.brass)
        }) {
            MBProgressBar(fraction: summary.level.progress, tint: MB.brass)
            Text(summary.xpLine).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            MBHairline()
            MBFigureGrid(items: figures)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("goals-overview")
    }

    private var figures: [MBFigureItem] {
        [MBFigureItem(label: "Today", value: summary.today.text),
         MBFigureItem(label: "This week", value: summary.thisWeek.text),
         MBFigureItem(label: "First steps", value: summary.firstSteps.text)]
    }
}
