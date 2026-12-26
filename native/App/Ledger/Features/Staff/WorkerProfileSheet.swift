import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct WorkerRef: Identifiable, Hashable {
    var id: Int
}

struct WorkerProfilePage: View {
    var worker: WorkerPopupRef
    var companyName: String
    @Environment(GameStore.self) private var store
    @State private var step = WorkerProfileSheet.Step.profile
    @State private var findAnalyst = false

    var body: some View {
        MBScroll(lazy: false) {
            WorkerProfileSheet(companyID: worker.companyID, employeeID: worker.id, step: $step, analyst: { findAnalyst = true })
                .padding(.bottom, MB.Space.xl)
        }
        .mbScreen(title: title, subtitle: step == .profile ? companyName : worker.name)
        .mbBack(step == .profile ? nil : { step = step.previous })
        .peopleRoom(worker.companyID)
        .swipeBackEnabled(canStep: { step != .profile }, step: { step = step.previous })
        .navigationDestination(isPresented: $findAnalyst) {
            GroupDirectorHirePage(role: "ana").environment(store)
        }
    }

    private var title: String {
        if step == .doing {
            let p: PeoplePronoun = PeoplePronoun.of(face: store.engine?.state.people[worker.id]?.faceKey, name: worker.name)
            return "How \(p.subject) is doing"
        }
        if step == .lead {
            let p: PeoplePronoun = PeoplePronoun.of(face: store.engine?.state.people[worker.id]?.faceKey, name: worker.name)
            return "How well \(p.subject) could lead"
        }
        return step.title ?? worker.name
    }
}

struct WorkerProfileSheet: View {
    enum Step: Hashable {
        case profile, course, duty, record, details, doing, work, report, lead

        var title: String? {
            switch self {
            case .profile: return nil
            case .course, .duty: return "Course or extra duty"
            case .record: return "Contract and warnings"
            case .details: return "Details"
            case .doing: return "How they are doing"
            case .work: return "How the work goes"
            case .report: return "Full report"
            case .lead: return "How well they could lead"
            }
        }

        var previous: Step {
            switch self {
            case .details: return .record
            case .work: return .doing
            case .lead: return .report
            default: return .profile
            }
        }
    }

    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    var companyID: Int
    var employeeID: Int
    @Binding var step: Step
    var analyst: () -> Void = {}

    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }

    private func discuss(_ chosen: ContractTalk.Topic?) {
        let topic: ContractTalk.Topic? = chosen ?? store.engine?.contractTalk(personID: employeeID)?.proposal.topic
        let cid: Int = companyID
        let eid: Int = employeeID
        let s: GameStore = store
        dismiss()
        Task { @MainActor in
            await MBMotion.sleep(0.6)
            s.push(.contractTalk(cid, eid, topic))
        }
    }

    private func showHome() {
        let route: NavRoute = .workerHome(companyID, employeeID)
        let s: GameStore = store
        dismiss()
        Task { @MainActor in
            await MBMotion.sleep(0.6)
            s.push(route)
        }
    }

    private func hire() {
        let cid: Int = companyID
        let s: GameStore = store
        dismiss()
        Task { @MainActor in
            await MBMotion.sleep(0.6)
            s.push(.hire(cid))
        }
    }

    private func go(_ s: Step) {
        withAnimation(MBMotion.fade) { step = s }
    }

    var body: some View {
        ZStack {
            switch step {
            case .profile:
                WorkerProfileBody(companyID: companyID, employeeID: employeeID, onDiscuss: { discuss(nil) }, onRaise: { discuss(.payRise) }, onStep: go)
                    .transition(.opacity)
            case .duty, .course:
                stepPage { WorkerExtraStep(companyID: companyID, employeeID: employeeID, step: step, go: go, hire: hire) }
            case .record:
                stepPage { WorkerRecordStep(companyID: companyID, employeeID: employeeID, change: { discuss(nil) }, details: { go(.details) }, onGone: dismiss) }
            case .details:
                stepPage { WorkerDetailsStep(companyID: companyID, employeeID: employeeID, onHome: showHome) }
            case .doing:
                stepPage { WorkerDoingStep(companyID: companyID, employeeID: employeeID, raise: { discuss(.payRise) }, talk: { discuss(nil) }, go: go) }
            case .work:
                stepPage { WorkerWorkStep(companyID: companyID, employeeID: employeeID) }
            case .report:
                stepPage {
                    PersonReportBody(companyID: companyID, personID: employeeID, promote: { discuss(.promotion) }, talk: { discuss(nil) },
                                     course: { go(.course) }, analyst: analyst, lead: { go(.lead) })
                }
            case .lead:
                stepPage { PersonLeadBody(companyID: companyID, personID: employeeID) }
            }
        }
        .animation(MBMotion.fade, value: step)
    }

    private func stepPage<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }
}

extension GameStore {
    func workerSummary(companyID: Int, employeeID: Int) -> WorkerProfileSummary? {
        let found: WorkerProfileSummary? = summary("worker.\(companyID).\(employeeID)") { (e: GameEngine) -> WorkerProfileSummary in
            WorkerProfileSummary.make(e, companyID: companyID, employeeID: employeeID)
        }
        return found?.exists == true ? found : nil
    }
}

struct WorkerProfileBody: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var onDiscuss: () -> Void
    var onRaise: () -> Void
    var onStep: (WorkerProfileSheet.Step) -> Void = { _ in }

    static func standard(_ value: Double, beside other: Double) -> String {
        let word: String = Words.level(value * 100, scale: .quality)
        guard word == Words.level(other * 100, scale: .quality) else { return word }
        return "\(word), \(Int((value * 100).rounded())) of 100"
    }

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let s = store.workerSummary(companyID: companyID, employeeID: employeeID) {
            content(s, e.currency(for: co))
                .transition(.opacity)
        } else {
            WorkerGone()
        }
    }

    private func content(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        let asked: Bool = s.requestTopic == "pay rise" && !s.onNotice
        let title: String = WorkerProfileSummary.pageTitle(first: s.firstName, weeksLeft: s.noticeLeft, asked: asked, underpaid: s.underpaid,
                                                          new: s.weeksToJudge > 0, mood: s.moodWord, verdict: s.verdict)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleCutout(face: faceName, name: s.name, height: 240, leaving: s.onNotice)
            PeopleHeadline(title: title, line: subline(s))
            PeopleFigures(figures: figures(s, cur))
            if let line = s.noticeLine { Text(line).mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            if let line = s.problemText { Text(line).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            if let says = s.says { PeopleSays(text: says, name: s.firstName) }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) { mainButtons }
                VStack(spacing: MB.Space.s) { mainButtons }
            }
            if !s.openPromises.isEmpty || !s.brokenPromises.isEmpty { promises(s) }
            rows(s)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func subline(_ s: WorkerProfileSummary) -> String {
        let base: String = WorkerProfileSummary.line(role: s.roleName, weeks: s.weeks, underpaid: s.underpaid, duty: nil)
        if s.underpaid { return base }
        let out: String = base + WorkerProfileSummary.raiseWords(s.sinceRaise, employed: s.weeks)
        guard ["Unhappy", "Mixed", "Leaving"].contains(s.moodWord), let reason = s.moodBad.first else { return out }
        return out + " " + reason + "."
    }

    private var faceName: String? { store.engine?.state.people[employeeID]?.faceKey }

    private func figures(_ s: WorkerProfileSummary, _ cur: Currency) -> [PeopleFigure] {
        let average: String = s.cityPay.map { ",\naverage \(cur.amount($0))" } ?? ""
        return [
            PeopleFigure(id: "worker-pay", value: cur.amount(s.monthlyWage), caption: "a month" + average, tint: s.underpaid ? MB.caution : MB.ink),
            PeopleFigure(id: "worker-skill", value: s.skillText, caption: "skill,\n" + s.skillWord.lowercased(), tint: s.verdict == .below ? MB.caution : MB.ink),
            PeopleFigure(id: "worker-hours", value: s.hours + " h", caption: (s.hoursLabel.hasPrefix("hours a") ? "a week," : "last 7 days,") + "\n" + (s.partTime ? "part time" : "full time")),
        ]
    }

    @ViewBuilder private var mainButtons: some View {
        PeopleWideButton(title: "Talk", primary: false, id: "worker-discuss", action: onDiscuss)
        PeopleWideButton(title: "Give a raise", id: "worker-raise", action: onRaise)
    }

    private func rows(_ s: WorkerProfileSummary) -> some View {
        MBRowStack {
            if s.duties.count > 1 || !s.courses.isEmpty {
                PeopleLink(icon: .licence, title: "Course or extra duty", value: s.dutyName ?? "None now", id: "worker-duty") {
                    onStep(s.courses.isEmpty ? .duty : .course)
                }
            }
            PeopleLink(icon: .document, title: "Contract and warnings", value: WorkerProfileSummary.warningWords(s.warnings), id: "worker-details") { onStep(.record) }
            PeopleLink(icon: .chartUp, title: "How \(s.pronoun.subject) is doing", value: s.moodWord, id: "worker-doing") { onStep(.doing) }
            PeopleLink(icon: .eye, title: "Full report", value: "What comes next", id: "worker-report") { onStep(.report) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("worker-more")
    }

    private func promises(_ s: WorkerProfileSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(s.openPromises) { x in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(x.text).mbText(.name, color: x.due ? MB.caution : MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(x.dueText).mbText(.caption, color: MB.inkSoft)
                    WrapRow(spacing: MB.Space.s) {
                        MBChip(title: "Keep it now") { keep(x.id) }
                        if x.canWait { MBChip(title: "Ask to wait") { wait(x.id) } }
                        if x.atRisk { MBChip(title: "Ask for 4 more weeks") { moreTime(x.id) } }
                    }
                }
            }
            ForEach(s.brokenPromises) { b in
                MBRow(title: b.text, subtitle: b.consequence) {
                    Text(b.status).mbText(.caption, color: MB.loss)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func keep(_ id: Int) {
        let eid = employeeID
        let r: PromiseReminders.Outcome? = store.act { $0.keepPromise(employeeID: eid, promiseID: id) }
        if case .notPossible(let why)? = r { MBHaptics.play(.refuse); store.show(why.isEmpty ? "That cannot be done now." : why, tone: "warn") }
        else { store.show("Promise kept.", tone: "good") }
    }

    private func moreTime(_ id: Int) {
        let eid = employeeID
        let r: StaffPromises.RenegotiateResult? = store.act { $0.renegotiatePromise(personID: eid, promiseID: id, newDueInWeeks: 4) }
        switch r {
        case .agreed(let said)?: store.show(said, tone: "n")
        case .refused(let said)?: MBHaptics.play(.refuse); store.show(said, tone: "warn")
        case .notPossible(let why)?: MBHaptics.play(.refuse); store.show(why.isEmpty ? "That cannot be moved." : why, tone: "warn")
        case nil: MBHaptics.play(.refuse); store.show("That cannot be moved.", tone: "warn")
        }
    }

    private func wait(_ id: Int) {
        let eid = employeeID
        let r: PromiseReminders.Outcome? = store.act { $0.askToWait(employeeID: eid, promiseID: id) }
        if case .notPossible(let why)? = r { MBHaptics.play(.refuse); store.show(why.isEmpty ? "They will not wait longer." : why, tone: "warn") }
        else { store.show("They agree to wait a little.", tone: "n") }
    }
}

struct WorkerGone: View {
    var body: some View {
        VStack(spacing: MB.Space.m) {
            MBIconView(.person, size: MB.Icon.l, color: MB.inkSoft)
            Text("This person no longer works here.").mbText(.body, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(MB.Space.xl)
    }
}
