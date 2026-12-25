import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct AtlasCyberCard: View {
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
        return MBCardSection(title: "Cyber", trailing: {
            Text(c.yearOdds > 0.1 ? "Likely to be hit this year" : c.yearOdds > 0.03 ? "Could be hit this year" : "Unlikely to be hit this year")
                .mbText(.micro, color: c.yearOdds > 0.1 ? MB.loss : MB.inkFaint)
        }) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBRowStack {
                    MBRow(title: "Attacks stopped") { Text("\(c.status.blocked)").mbText(.rowFigure) }
                    MBRow(title: "Cost a month") { Text(cur.compact(c.monthlyNow)).mbText(.rowFigure) }
                    MBRow(title: "Online attacks cover") { Text(c.insured ? "Yes" : "No").mbText(.rowFigure, color: c.insured ? MB.gain : MB.ink) }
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
                Text(c.status.level == 0 ? "Free" : cur.compact(c.levelCosts[c.status.level]) + " a month").mbText(.micro, color: MB.inkFaint)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.s) {
                        backupsRow(c)
                        Spacer(minLength: MB.Space.s)
                        trainButton(c, cur)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        backupsRow(c)
                        trainButton(c, cur)
                    }
                }
                if let last = c.status.log.first {
                    Text("Last: \(last.text)").mbText(.caption, color: MB.inkFaint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func backupsRow(_ c: CyberInfo) -> some View {
        HStack(spacing: MB.Space.s) {
            MBSwitch(isOn: Binding(
                get: { c.status.backups },
                set: { _ in store.settle(store.act { $0.toggleBackups(companyID: company.id) }, c.status.backups ? "Offline backups switched off." : "Offline backups switched on.") }
            ), label: "Offline backups")
            Text("Offline backups").mbText(.body)
        }
    }

    private func trainButton(_ c: CyberInfo, _ cur: Currency) -> some View {
        Button((c.status.trainedUntil ?? 0) > engine.state.week ? "Staff trained" : "Train staff · " + cur.compact(c.trainingCost)) {
            let r = store.act { $0.trainStaff(companyID: company.id) }
            if case .refused(let why)? = r { store.show(why, tone: "warn") } else if r != nil { store.show("Staff training booked.", tone: "good") }
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .small))
    }
}
