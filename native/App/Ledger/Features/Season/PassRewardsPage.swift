import SwiftUI
import Simulation

struct PassRewardsPage: View {
    @ObservedObject private var model = SeasonModel.shared

    var body: some View {
        let s: SeasonSummary = SeasonSummary.make(pass: model.pass, premium: false, today: model.today, settled: nil)
        ScrollView {
            Group {
                if s.owned.isEmpty {
                    MBEmptyState(drawing: .emptySeason, title: "Rewards you claim from the pass stand here.")
                        .frame(maxWidth: .infinity)
                        .mbCard()
                        .accessibilityIdentifier("empty-season")
                } else {
                    VStack(spacing: 0) {
                        ForEach(s.owned) { (r: SeasonReward) in row(r) }
                    }
                    .mbCard()
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .mbScreen(title: "Your season rewards")
    }

    private func row(_ r: SeasonReward) -> some View {
        let on: Bool = model.pass.equipped[r.kind.rawValue] == r.id
        return MBRow(title: r.title, subtitle: r.kindLabel + ". " + r.detail, leading: {
            PassPicture(reward: r, size: 36)
        }, trailing: {
            if on {
                MBStatusPill(text: "In use", state: .ok)
            } else if r.kind.isEquippable {
                MBChip(title: "Use") { _ = model.equip(r.id) }
            }
        })
    }
}
