import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct WorkerRecordStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var change: () -> Void
    var details: () -> Void
    var onGone: () -> Void
    @State private var warning = false
    @State private var letting = false

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let s = store.workerSummary(companyID: companyID, employeeID: employeeID) {
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                pay(s, cur)
                facts(s)
                PeopleWideButton(title: "Change the contract", id: "worker-change-contract", action: change)
                MBRowStack(inset: 0) {
                    PeopleLink(icon: nil, title: "Written warning", note: warningNote(s), id: "worker-warning") { warning.toggle() }
                    if warning {
                        MBConfirmButton(title: "Give a written warning", doneTitle: "Warning given", identifier: "worker-warn") { warn(s.firstName) }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, MB.Space.s)
                    }
                    PeopleLink(icon: nil, title: "Let \(s.firstName) go", note: letGoNote(s, cur), danger: true, id: "worker-letgo-row") { letting.toggle() }
                    if letting { letGo(s, cur) }
                    PeopleLink(icon: nil, title: "Details", note: "Last raise, hours worked, history", id: "worker-record-details", action: details)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            WorkerGone()
        }
    }

    private func pay(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(cur.amount(s.monthlyWage)).mbText(.pageTitle, color: s.underpaid ? MB.caution : MB.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(WorkerProfileSummary.cityLine(s.monthlyWage, city: s.cityPay ?? 0)).mbText(.body, color: MB.inkSoft)
            if s.underpaid, let fair = s.fairPay {
                Text("People this good get \(cur.amount(fair)) a month").mbText(.caption, color: MB.caution)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func facts(_ s: WorkerProfileSummary) -> some View {
        let hours: String = (s.partTime ? "Part time, " : "Full time, ") + HireWords.hoursNumber(s.contractHours) + " a week"
        return MBRowStack(inset: 0) {
            MBRow(title: "Hours") { Text(hours).mbText(.caption, color: MB.inkSoft) }
            if !s.startedText.isEmpty { MBRow(title: "Started") { Text(s.startedText).mbText(.caption, color: MB.inkSoft) } }
            ForEach(s.contractRows.filter { $0.id == "ends" || $0.id == "season" }) { (r: InfoRow) in
                MBRow(title: r.label, subtitle: r.sub.isEmpty ? nil : r.sub) { Text(r.value).mbText(.caption, color: MB.inkSoft) }
            }
            MBRow(title: "Notice from you") { Text(WorkerProfileSummary.weeksWords(s.noticeFromYou) + ", without cause").mbText(.caption, color: MB.inkSoft) }
            MBRow(title: "Notice from \(s.pronoun.object)") { Text(HireWords.weeksText(s.noticeFromThem)).mbText(.caption, color: MB.inkSoft) }
        }
    }

    private func warningNote(_ s: WorkerProfileSummary) -> String {
        let count: String = s.warnings == 0 ? "None yet." : s.warnings == 1 ? "1 so far." : "\(s.warnings) so far."
        return s.documented ? count + " Enough on file to let \(s.pronoun.object) go for cause." : count + " With two, letting \(s.pronoun.object) go is easy to defend."
    }

    private func letGoNote(_ s: WorkerProfileSummary, _ cur: Currency) -> String {
        let range: String = "\(cur.amount(s.compensationLow)) to \(cur.amount(s.compensationHigh))"
        return WorkerProfileSummary.letGoLine(cost: cur.amount(s.severance), after: s.claimAfterWeeks, range: range, documented: s.documented, s.pronoun)
    }

    private func warn(_ name: String) {
        let cid = companyID, eid = employeeID
        let worked = store.act { $0.warnStaff(companyID: cid, staffID: eid) } ?? nil
        if worked == nil { MBHaptics.play(.refuse); store.show("The warning could not be given now.", tone: "warn"); return }
        store.show(worked == true ? "The warning worked. \(name) has improved." : "Warning on file for \(name).", tone: worked == true ? "good" : "n")
    }

    @ViewBuilder private func letGo(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        let refusal: String? = store.engine?.teamPromiseRefusal(personID: employeeID)
        if let refusal, !s.documented {
            Text(refusal).mbText(.caption, color: MB.caution).accessibilityIdentifier("worker-promised").padding(.vertical, MB.Space.s)
        } else {
            MBConfirmButton(title: "Let \(s.firstName) go", doneTitle: "Let go", tone: .danger, identifier: "worker-letgo") { dismissStaff(s, cur) }
                .frame(maxWidth: .infinity)
                .padding(.vertical, MB.Space.s)
        }
    }

    private func dismissStaff(_ s: WorkerProfileSummary, _ cur: Currency) {
        let cid = companyID, eid = employeeID
        guard let r = store.act({ $0.dismissStaff(companyID: cid, staffID: eid) }) ?? nil else {
            store.show("This person no longer works here.", tone: "warn")
            onGone()
            return
        }
        TeamWallMemory.shared.expectLeave(companyID: companyID, ids: [employeeID])
        let text: String = r.claimedUnfairDismissal
            ? "\(s.name) is gone, and claimed unfair dismissal: \(cur.amount(r.compensation)) paid on top of \(cur.amount(r.severance)) severance."
            : (r.severance > 0 ? "\(s.name) has left. Severance paid: \(cur.amount(r.severance))." : "\(s.name) has left.")
        store.show(text, tone: r.claimedUnfairDismissal ? "bad" : "n")
        onGone()
    }
}

struct WorkerDetailsStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var onHome: () -> Void

    var body: some View {
        if let s = store.workerSummary(companyID: companyID, employeeID: employeeID) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                WorkerHomeBlock(companyID: companyID, employeeID: employeeID, open: onHome)
                facts(s.contractRows.filter { $0.id == "type" || $0.id == "working" } + s.recordRows)
                if !s.historyRows.isEmpty {
                    Text("History").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                    facts(s.historyRows)
                }
            }
        } else {
            WorkerGone()
        }
    }

    private func facts(_ rows: [InfoRow]) -> some View {
        MBRowStack(inset: 0) {
            ForEach(rows) { r in
                MBRow(title: r.label, subtitle: r.sub.isEmpty ? nil : r.sub) {
                    Text(r.value).mbText(.name, color: MB.ink)
                }
            }
        }
    }
}
