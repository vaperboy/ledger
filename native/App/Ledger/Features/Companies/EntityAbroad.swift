import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct EntityAbroadSummary: ScreenSummary {
    struct Line: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var weeks: String
        var cost: String
        var note: String
    }

    var lines: [Line]
    var locked: Bool
    var requirement: String
    var progress: Double
    var progressText: String
    var visible: Bool
    var companyName: String

    @MainActor static func make(_ e: GameEngine, companyID: Int) -> EntityAbroadSummary {
        guard let co = e.state.company(companyID), co.status == .open, !co.value("franchise")["fran"].bool else {
            return EntityAbroadSummary(lines: [], locked: false, requirement: "", progress: 0, progressText: "", visible: false, companyName: "")
        }
        if !e.levelOpen(.abroad) {
            let p: LevelGates.Progress = LevelGates.progress(.abroad, e.state)
            return EntityAbroadSummary(lines: [], locked: true, requirement: LevelGates.lockLine(.abroad), progress: p.fraction,
                                 progressText: "\(p.xpToGo) XP to go", visible: true, companyName: co.name)
        }
        let have: Set<String> = Set(Abroad.foreignCountries(e.state))
        let lines: [Line] = e.abroadOptions(companyID: companyID).map { (o: Abroad.Option) -> Line in
            let cur: Currency = e.context.currency(o.countryCode, e.state)
            return Line(id: o.countryCode, name: o.name, weeks: "\(Int(o.registrationWeeks)) weeks to open", cost: cur.tidyShort(o.estimatedStartCost),
                        note: have.contains(o.countryCode) ? "You operate here" : (o.hasDesk ? "Head-office desk" : ""))
        }
        return EntityAbroadSummary(lines: lines, locked: false, requirement: "", progress: 0, progressText: "", visible: true, companyName: co.name)
    }
}

struct EntityAbroadSection: View {
    @Environment(GameStore.self) var store
    let companyID: Int
    @State private var all = false

    private let limit: Int = 8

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
            Text("A foreign subsidiary of \(sum.companyName) is a new company that takes part of its brand along.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if sum.lines.isEmpty {
                Text("This trade cannot be opened in any other country.").mbText(.caption, color: MB.inkFaint)
            } else {
                let shown: [EntityAbroadSummary.Line] = all ? sum.lines : Array(sum.lines.prefix(limit))
                MBRowStack {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { (n: Int, l: EntityAbroadSummary.Line) in
                        Button { MBHaptics.play(.tick); store.push(.abroad(companyID)) } label: {
                            MBRow(title: l.name, subtitle: l.note.isEmpty ? l.weeks : l.weeks + " \u{00B7} " + l.note, chevron: true,
                                  trailing: { Text(l.cost).mbText(.rowFigure, color: MB.ink) })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .mbStagger(n >= limit ? n - limit : 0)
                    }
                }
                .padding(.horizontal, MB.Space.l)
                .mbCard()
                if sum.lines.count > limit {
                    Button(all ? "Show fewer" : "Show all \(sum.lines.count) countries") {
                        MBHaptics.play(.tick)
                        withAnimation(MBMotion.enter) { all.toggle() }
                    }
                    .buttonStyle(MBQuietButtonStyle())
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }
}
