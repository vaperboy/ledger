import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct EntityAbroadSummary: ScreenSummary {
    var locked: Bool
    var requirement: String
    var progress: Double
    var progressText: String
    var visible: Bool
    var companyName: String

    @MainActor static func make(_ e: GameEngine, companyID: Int) -> EntityAbroadSummary {
        guard let co = e.state.company(companyID), co.status == .open, !co.value("franchise")["fran"].bool else {
            return EntityAbroadSummary(locked: false, requirement: "", progress: 0, progressText: "", visible: false, companyName: "")
        }
        if !e.levelOpen(.abroad) {
            let p: LevelGates.Progress = LevelGates.progress(.abroad, e.state)
            return EntityAbroadSummary(locked: true, requirement: LevelGates.lockLine(.abroad), progress: p.fraction,
                                       progressText: "\(p.xpToGo) XP to go", visible: true, companyName: co.name)
        }
        return EntityAbroadSummary(locked: false, requirement: "", progress: 0, progressText: "", visible: true, companyName: co.name)
    }
}

struct EntityAbroadSection: View {
    @Environment(GameStore.self) var store
    let companyID: Int
    var body: some View {
        let sum: EntityAbroadSummary? = store.summary("entityAbroad.\(companyID)") { (e: GameEngine) -> EntityAbroadSummary in EntityAbroadSummary.make(e, companyID: companyID) }
        if let sum, sum.visible {
            if sum.locked {
                MBLockedCard(title: "Expand abroad", requirement: sum.requirement, progress: sum.progress, progressText: sum.progressText)
            } else {
                openSection(sum)
            }
        }
    }

    @ViewBuilder private func openSection(_ sum: EntityAbroadSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Expand abroad").mbText(.cardTitle, color: MB.inkBright)
            Button { MBHaptics.play(.tick); store.push(.abroad(companyID)) } label: {
                MBRow(title: "Pick a country", subtitle: "A foreign subsidiary of \(sum.companyName) is a new company that takes part of its brand along.", chevron: true,
                      trailing: { EmptyView() })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("grow-abroad")
            .padding(.horizontal, MB.Space.l)
            .mbCard()
        }
    }
}
