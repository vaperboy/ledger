import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct WorkerDoingStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var raise: () -> Void
    var talk: () -> Void
    var go: (WorkerProfileSheet.Step) -> Void

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let s = store.workerSummary(companyID: companyID, employeeID: employeeID) {
            let cur: Currency = e.currency(for: co)
            let leaving: Bool = s.noticeLeft > 0
            let waits: Bool = s.underpaid || s.requestTopic == "pay rise"
            let move: WorkerProfileSummary.Move = WorkerProfileSummary.move(leaving: leaving, problem: s.canTalk, below: s.verdict == .below,
                                                                          waits: waits, hasCourses: !s.courses.isEmpty)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    PeopleRoundFace(face: e.state.people[employeeID]?.faceKey, name: s.name)
                    PeopleHeadline(title: !leaving && s.underpaid
                        ? WorkerProfileSummary.thinking(s.moodWord, underpaid: true, s.pronoun)
                        : WorkerProfileSummary.doingTitle(first: s.firstName, weeksLeft: s.noticeLeft, waits: waits, mood: s.moodWord,
                                                          verdict: s.verdict, s.pronoun, new: s.weeksToJudge > 0))
                }
                if leaving {
                    if let rise = s.raiseToStay {
                        Text("A raise of \(cur.amount(rise)) a month or more makes \(s.pronoun.object) stay.")
                            .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    button(move, s)
                } else {
                    mood(s)
                }
                reasons(s, cur)
                if s.underpaid && !leaving { payAndSkill(s) } else { skill(s) }
                if s.workLines.isEmpty { tooEarly(s) }
                MBRowStack {
                    if s.canTalk && move != .talkProblem {
                        PeopleLink(icon: .feedback, title: WorkerProfileSummary.problemButton(s.problemKey), value: "Helps half the time", id: "worker-talk") { problem() }
                    }
                    if !s.workLines.isEmpty {
                        PeopleLink(icon: .list, title: "How the work goes", value: WorkerProfileSummary.workShort(s.workLines, late: s.late), id: "worker-work") { go(.work) }
                    }
                }
                if !leaving { button(move, s) }
            }
        } else {
            WorkerGone()
        }
    }

    @ViewBuilder private func button(_ move: WorkerProfileSummary.Move, _ s: WorkerProfileSummary) -> some View {
        switch move {
        case .raise: PeopleWideButton(title: "Give a raise", id: "worker-raise", action: raise)
        case .talkProblem: PeopleWideButton(title: WorkerProfileSummary.problemButton(s.problemKey), id: "worker-talk") { problem() }
        case .course: PeopleWideButton(title: "Send on a course", id: "worker-send-course") { go(.course) }
        case .talk: PeopleWideButton(title: "Talk", id: "worker-discuss", action: talk)
        }
    }

    private func problem() {
        let cid = companyID, eid = employeeID
        let ok = store.act { $0.talkToStaff(companyID: cid, staffID: eid) } ?? nil
        store.show(ok == true ? "The talk helped: the problem is gone." : "The talk did not help. A warning is noted.", tone: ok == true ? "good" : "warn")
    }

    private func mood(_ s: WorkerProfileSummary) -> some View {
        let tint: Color = s.moodWord == "Happy" || s.moodWord == "Content" ? MB.gain : MB.caution
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Mood").mbText(.body)
                Spacer(minLength: MB.Space.s)
                Text(s.moodWord).mbText(.name)
            }
            MBProgressBar(fraction: s.mood ?? 0, tint: tint, height: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mood, \(s.moodWord)")
    }

    private func reasons(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Why").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            ForEach(s.moodBad, id: \.self) { (text: String) in
                if text == WorkerProfileSummary.cap(StaffProfile.underpaidReason) {
                    PeopleReason(text: "Paid less than \(s.roleName.lowercased())s this good usually get", note: payNote(s, cur), good: false)
                } else {
                    PeopleReason(text: text, good: false)
                }
            }
            if s.disengaged { PeopleReason(text: "\(s.pronoun.Subject) has lost interest in the work", good: false) }
            if let t = s.problemText { PeopleReason(text: t, good: false, serious: true) }
            ForEach(s.moodGood, id: \.self) { PeopleReason(text: $0, good: true) }
            if s.moodBad.isEmpty && s.moodGood.isEmpty && s.problemText == nil && !s.disengaged {
                Text("Nothing good or bad stands out yet.").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func payNote(_ s: WorkerProfileSummary, _ cur: Currency) -> String? {
        guard let city = s.cityPay else { return nil }
        let gap: Double = s.monthlyWage - city
        let side: String = gap >= 0 ? "more" : "less"
        return "\(s.pronoun.Subject) gets \(cur.amount(abs(gap))) \(side) than the average \(s.roleName.lowercased()), but \(s.pronoun.owner) skill is \(s.skillText)."
    }

    private func skill(_ s: WorkerProfileSummary) -> some View {
        let below: Bool = s.verdict == .below
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("\(s.pronoun.Owner) work").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            level("For this pay, the work should be", WorkerProfileBody.standard(s.expected, beside: s.delivers), s.expected, MB.brass)
            level("\(s.pronoun.Owner) work is", below ? "Not there yet" : WorkerProfileBody.standard(s.delivers, beside: s.expected), s.delivers, below ? MB.caution : MB.gain)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                MBIconView(below ? .minus : .check, size: MB.Icon.s, color: below ? MB.caution : MB.gain)
                Text(below ? "Below what you pay for. \(s.pronoun.Owner) skill is \(s.skillText)" + (s.courses.isEmpty ? "." : ", and a course can help.")
                     : WorkerProfileSummary.verdictPlain(s.verdict) + " \(s.pronoun.Owner) skill is \(s.skillText).")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func payAndSkill(_ s: WorkerProfileSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Pay and skill").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            level("\(s.pronoun.Owner) pay asks for", WorkerProfileBody.standard(s.expected, beside: s.delivers), s.expected, MB.brass)
            level("\(s.pronoun.Owner) skill gives", WorkerProfileBody.standard(s.delivers, beside: s.expected), s.delivers, MB.gain)
            Text(WorkerProfileSummary.verdictPlain(s.verdict)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tooEarly(_ s: WorkerProfileSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("How the work goes").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            Text("Too early to say. Look again in \(HireWords.weeksText(s.weeksToJudge)).").mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("worker-too-early")
    }

    private func level(_ title: String, _ word: String, _ value: Double, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(title).mbText(.body)
                Spacer(minLength: MB.Space.s)
                Text(word).mbText(.name)
            }
            MBProgressBar(fraction: value, tint: tint, height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}

struct WorkerWorkStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int

    var body: some View {
        if let e = store.engine, let s = store.workerSummary(companyID: companyID, employeeID: employeeID) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    PeopleRoundFace(face: e.state.people[employeeID]?.faceKey, name: s.name)
                    PeopleHeadline(title: WorkerProfileSummary.workTitle(s.workLines, s.pronoun))
                }
                if s.workLines.isEmpty {
                    Text(s.workSummary ?? "Too early to say.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("What you have seen in the last 13 weeks.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        ForEach(s.workLines) { (line: WorkerProfileSummary.WorkLine) in
                            PeopleReason(text: WorkerProfileSummary.aspectTitle(line.aspect, s.pronoun), note: line.text, good: line.good)
                        }
                        if s.learned { PeopleReason(text: "Learning", note: "Has learned new things here.", good: true) }
                    }
                }
                if !s.performanceNote.isEmpty { Text(s.performanceNote).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
        } else {
            WorkerGone()
        }
    }

}
