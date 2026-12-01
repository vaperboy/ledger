import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CompanySecurityCard: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let c = engine.cyberInfo(company)
        let cur = engine.currency(for: company)
        let level = Binding<Int>(
            get: { c.status.level },
            set: { i in
                MBHaptics.play(.select)
                store.settle(store.act { $0.setCyberLevel(companyID: company.id, level: i) }, "Cyber protection: \(Cyber.levels[i].name).", same: "That protection level is already in place.")
            }
        )
        return PageGroup(title: "Cyber", trailing: {
            Text(c.yearOdds > 0.1 ? "Likely to be hit this year" : c.yearOdds > 0.03 ? "Could be hit this year" : "Unlikely to be hit this year")
                .mbText(.micro, color: c.yearOdds > 0.1 ? MB.loss : MB.inkFaint)
        }) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .top, spacing: MB.Space.l) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("\(c.status.blocked)").mbText(.cardFigure)
                        Text("attacks stopped").mbText(.caption, color: MB.inkFaint)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(cur.tidyShort(c.monthlyNow)).mbText(.cardFigure)
                        Text("a month").mbText(.caption, color: MB.inkFaint)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(c.insured ? "Yes" : "No").mbText(.cardFigure, color: c.insured ? MB.gain : MB.ink)
                        Text("cyber insurance").mbText(.caption, color: MB.inkFaint)
                    }
                }
                if company.managerID != nil {
                    HStack {
                        Text(c.status.managerPicks ? "Your manager picks the level, keeps the backups and books the training." : "Your choice stands.").mbText(.caption, color: MB.inkFaint)
                        Spacer()
                        if !c.status.managerPicks {
                            Button("Leave it to the manager") {
                                store.act { $0.leaveCyberToManager(companyID: company.id) }
                                store.saved("your manager now picks the IT protection")
                            }
                            .buttonStyle(MBQuietButtonStyle())
                        }
                    }
                }
                MBSegmented(selection: level, items: Array(Cyber.levels.indices), title: { Cyber.levels[$0].name }, style: .tabs, label: "Cyber protection level")
                Text(Cyber.levels[c.status.level].text).mbText(.caption, color: MB.inkFaint)
                Text(c.status.level == 0 ? "Free" : cur.tidyShort(c.levelCosts[c.status.level]) + " a month").mbText(.micro, color: MB.inkFaint)
                HStack {
                    MBSwitch(isOn: Binding(
                        get: { c.status.backups },
                        set: { _ in store.settle(store.act { $0.toggleBackups(companyID: company.id) }, c.status.backups ? "Offline backups switched off." : "Offline backups switched on.") }
                    ), label: "Offline backups")
                    Text("Offline backups").mbText(.body)
                    Spacer()
                    Button((c.status.trainedUntil ?? 0) > engine.state.week ? "Staff trained" : "Train staff · " + cur.tidyShort(c.trainingCost)) {
                        let r = store.act { $0.trainStaff(companyID: company.id) }
                        if case .refused(let why)? = r { store.show(why, tone: "warn") } else if r != nil { store.show("Staff training booked.", tone: "good") }
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                }
                if let last = c.status.log.first {
                    Text("Last: \(last.text)").mbText(.caption, color: MB.inkFaint)
                }
            }
        }
    }
}
