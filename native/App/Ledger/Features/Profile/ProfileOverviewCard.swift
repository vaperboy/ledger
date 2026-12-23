import SwiftUI
import GameCore
import Simulation

struct ProfileOverviewCard: View {
    let summary: ProfileSummary
    let plan: String
    let seal: Double
    let onLevel: () -> Void

    var body: some View {
        MBCardSection("Account") {
            MBFigureGrid(items: figures)
            MBHairline()
            MBRowStack {
                levelRow
                MBRow(title: "Plan", leading: { MBIconWell(icon: .crown) }, trailing: { Text(plan).mbText(.rowFigure) })
                    .accessibilityIdentifier("profile-plan")
            }
        }
    }

    private var figures: [MBFigureItem] {
        summary.card.figures.map { (f: PlayerCardFigure) -> MBFigureItem in MBFigureItem(label: f.title, value: f.value) }
    }

    private var levelRow: some View {
        Button {
            MBHaptics.play(.tick)
            onLevel()
        } label: {
            MBRow(title: "Level \(summary.level.level)", subtitle: summary.rank, chevron: true) {
                MBRingGauge(value: summary.level.progress, label: "Level progress", tone: .brass, size: .s28, centre: nil)
                    .scaleEffect(seal)
            } trailing: {
                Text(summary.xpLine).mbText(.caption, color: MB.brass)
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityLabel("Level \(summary.level.level), \(summary.rank). Shows every level and what it unlocks.")
        .accessibilityIdentifier("profile-level")
    }
}
