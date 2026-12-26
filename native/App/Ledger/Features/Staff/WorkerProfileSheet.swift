import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct WorkerRef: Identifiable, Hashable {
    var id: Int
}

struct InfoRow: Equatable, Sendable, Identifiable {
    let id: String
    var label: String
    var value: String
    var sub: String
}

struct WorkerProfileSummary: ScreenSummary {
    struct Promise: Equatable, Sendable, Identifiable {
        var id: Int
        var text: String
        var dueText: String
        var due: Bool
        var canWait: Bool
        var atRisk: Bool
    }

    struct BrokenPromise: Equatable, Sendable, Identifiable {
        var id: Int
        var text: String
        var consequence: String
        var status: String
    }

    struct WorkLine: Equatable, Sendable, Identifiable {
        var id: String
        var aspect: String
        var text: String
        var good = true
    }

    struct Course: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var cost: Double
        var benefit: String
        var size: String
    }

    struct Duty: Equatable, Sendable, Identifiable {
        var id: String?
        var name: String
        var effect: String
        var taken = false
    }

    var exists = false
    var name = ""
    var firstName = ""
    var face: MBArtKey?
    var roleName = ""
    var tenureText = ""
    var dutyID: String?
    var dutyName: String?
    var mood: Double?
    var moodWord = ""
    var onNotice = false
    var currencyCode = ""
    var monthlyWage = 0.0
    var cityPay: Double?
    var fairPay: Double?
    var underpaid = false
    var requestTopic: String?
    var expected = 0.0
    var delivers = 0.0
    var verdict = WorkVerdict.expected
    var outlook = StaffProfile.CourseOutlook.worthwhile
    var performanceNote = ""
    var openPromises: [Promise] = []
    var brokenPromises: [BrokenPromise] = []
    var problemText: String?
    var noticeLine: String?
    var moodBad: [String] = []
    var moodGood: [String] = []
    var workLines: [WorkLine] = []
    var workSummary: String?
    var disengaged = false
    var learned = false
    var contractRows: [InfoRow] = []
    var historyRows: [InfoRow] = []
    var recordRows: [InfoRow] = []
    var extras = false
    var courses: [Course] = []
    var duties: [Duty] = []
    var canTalk = false
    var severance = 0.0
    var documented = false
    var compensationLow = 0.0
    var compensationHigh = 0.0
    var says: String?
    var skillText = ""
    var hours = ""
    var hoursLabel = ""

    static func skillText(_ stars: Int) -> String { "\(stars) of \(StaffProfile.topStars)" }
    var contractLine = ""
    var companyName = ""
    var female = false
    var weeks = 0
    var skillStars = 0
    var skillWord = ""
    var partTime = false
    var warnings = 0
    var startedText = ""
    var contractHours = 0.0
    var noticeFromYou = 0.0
    var noticeFromThem = 0
    var claimAfterWeeks: Int?
    var noticeLeft = 0
    var raiseToStay: Double?
    var problemKey: String?
    var holders: [String: String] = [:]

    var pronoun: PeoplePronoun { female ? .she : .he }

    static func requestTitle(_ first: String) -> String { "\(first) would like more pay" }

    static func moodLabel(_ word: String, wantsPay: Bool) -> String { wantsPay ? "Wants more pay" : word }

    static func doingTitle(first: String, weeksLeft: Int, waits: Bool, mood: String, verdict: WorkVerdict, _ p: PeoplePronoun) -> String {
        if weeksLeft > 0 { return "\(first) leaves in \(HireWords.weeksText(weeksLeft))" }
        if verdict == .below { return "\(p.Subject) is not there yet" }
        if waits { return "\(p.Subject) does well, but waits for a raise" }
        if mood == "Unhappy" { return "\(p.Subject) is unhappy" }
        return verdict == .better ? "\(p.Subject) does well" : "\(p.Subject) does the job"
    }

    enum Move: Equatable { case raise, talkProblem, course, talk }

    static func move(leaving: Bool, problem: Bool, below: Bool, waits: Bool, hasCourses: Bool) -> Move {
        if leaving { return .raise }
        if problem { return .talkProblem }
        if below && hasCourses { return .course }
        return waits ? .raise : .talk
    }

    static func problemButton(_ key: String?) -> String { key == "late" ? "Talk about being late" : "Talk about the problem" }

    static func workValue(_ bad: Int, total: Int) -> String {
        if total == 0 { return "Too early to say" }
        return bad == 0 ? "All good" : bad == 1 ? "1 thing to fix" : "\(bad) things to fix"
    }

    static func aspectTitle(_ aspect: String, _ p: PeoplePronoun) -> String {
        switch aspect {
        case "Completed work": return "Work done"
        case "Independence": return "On \(p.owner) own"
        case "Reliability": return "On time"
        case "Initiative": return "Ideas"
        case "Communication": return "Telling you"
        default: return aspect
        }
    }

    static func line(role: String, weeks: Int, underpaid: Bool, duty: String?) -> String {
        let here: String = weeks <= 0 ? "new this week" : "\(HireWords.weeksText(weeks)) here"
        var out: String = "\(role), \(here)."
        if underpaid { out += " Top \(role.lowercased())s earn more." }
        if let duty { out += " Duty: \(duty)." }
        return out
    }

    static func verdictPlain(_ v: WorkVerdict) -> String {
        switch v {
        case .better: return "More skill than you pay for."
        case .expected: return "About what you pay for."
        case .below: return "Less skill than you pay for."
        }
    }

    static func thinking(_ word: String, underpaid: Bool, _ p: PeoplePronoun) -> String {
        if underpaid { return "\(p.Subject) thinks \(p.subject) is worth more" }
        switch word {
        case "Unhappy": return "\(p.Subject) is unhappy"
        case "Mixed": return "\(p.Subject) has mixed feelings"
        case "Leaving": return "\(p.Subject) is leaving"
        default: return "\(p.Subject) likes it here"
        }
    }

    static func cityLine(_ pay: Double, city: Double) -> String {
        guard city > 0 else { return "a month" }
        let percent: Int = Int(((pay / city - 1) * 100).rounded())
        if percent == 0 { return "a month, at the city average" }
        return "a month, " + Figures.percentPoints(Double(abs(percent)), decimals: 0) + (percent > 0 ? " above" : " below") + " the city average"
    }

    static func weeksWords(_ v: Double) -> String { String(format: "%g", v) + (v == 1 ? " week" : " weeks") }

    static func letGoLine(cost: String, after weeks: Int?, range: String, documented: Bool, _ p: PeoplePronoun) -> String {
        if documented { return "Costs \(cost). Easy to defend." }
        guard let weeks else { return "Costs \(cost)." }
        return "Costs \(cost). After \(HireWords.weeksText(weeks)) here \(p.subject) may also claim unfair dismissal and win \(range)."
    }

    static func moodReason(word: String, reason: String?) -> String? {
        ["Unhappy", "Mixed", "Leaving"].contains(word) ? reason.map(cap) : nil
    }

    static func moodHeading(_ word: String) -> String {
        switch word {
        case "Leaving": return "Why they are leaving"
        case "Mixed": return "Why their mood is mixed"
        default: return "Why they are \(word.lowercased())"
        }
    }

    static func verdictChip(_ v: WorkVerdict) -> String {
        switch v {
        case .better: return "Better than expected"
        case .expected: return "As expected"
        case .below: return "Below expected"
        }
    }

    static func verdictLine(_ v: WorkVerdict) -> String {
        switch v {
        case .better: return "Better than the pay asks"
        case .expected: return "About what the pay asks"
        case .below: return "Below what the pay asks"
        }
    }

    static func courseRowLine(_ outlook: StaffProfile.CourseOutlook) -> String {
        switch outlook {
        case .worthwhile: return "They may get better at the job"
        case .littleToGain: return "Already top skill, little to gain"
        case .nothingToGain: return "Already as good as they can get"
        }
    }

    static func courseSkillLine(_ outlook: StaffProfile.CourseOutlook, skill: String) -> String {
        switch outlook {
        case .worthwhile: return "Skill \(skill) now."
        case .littleToGain: return "Skill \(skill). No more stars to gain; their work can still improve a little."
        case .nothingToGain: return "Already as good as they can get."
        }
    }

    static func courseNews(_ course: String, result: String, gained: Bool, poached: Bool) -> (text: String, tone: String) {
        let news: String = "\(course): \(result)."
        if poached { return (news + " A competitor then poached them.", "warn") }
        return (news, gained ? "good" : "n")
    }

    static func raiseAge(_ weeks: Int?) -> String {
        guard let weeks else { return "No raise yet" }
        return weeks <= 0 ? "This week" : "\(HireWords.weeksText(weeks)) ago"
    }

    static func noticeText(quit: Int, dismissal: Double) -> String {
        let own: String = String(format: "%g", dismissal) + (dismissal == 1 ? " week" : " weeks")
        return "If they quit: \(HireWords.weeksText(quit)). If you let them go without a good reason: \(own)."
    }

    static func contractLine(type: String, warnings: Int) -> String {
        let count: String = warnings == 0 ? "no warnings" : (warnings == 1 ? "1 warning" : "\(warnings) warnings")
        return type + ", " + count
    }

    static func make(_ e: GameEngine, companyID: Int, employeeID: Int) -> WorkerProfileSummary {
        guard let co = e.state.company(companyID), let p = e.workerProfile(companyID: companyID, employeeID: employeeID) else { return WorkerProfileSummary() }
        let s: StaffProfile.Profile? = e.staffProfile(companyID: companyID, staffID: employeeID)
        let roles: [RoleOption] = e.recommendedRoles(companyID: companyID)
        let talk: ContractTalk.Talk? = e.contractTalk(personID: employeeID)
        let open: [WorkerPromise] = e.promises(of: employeeID, companyID: companyID).filter { $0.isOpen }
        let broken: [StaffPromises.Promise] = e.promises(personID: employeeID).filter { $0.status == .broken }
        let cur: Currency = e.currency(for: co)
        let week: Int = e.state.week
        let word: String = s?.mood.word ?? p.mood
        let weeks: Int = p.weeksEmployed
        var r = WorkerProfileSummary()
        r.exists = true
        r.name = p.name
        r.firstName = HireWords.first(p.name)
        r.face = e.state.people[employeeID]?.faceKey.map { MBArtKey.face($0) }
        r.roleName = p.roleName
        r.tenureText = HireWords.tenure(weeks)
        r.dutyID = p.duty
        r.dutyName = p.duty.map { id in roles.first { $0.id == id }?.name ?? id }
        r.mood = MoodScale.value(word)
        r.moodWord = word
        r.onNotice = (s?.noticeWeeks ?? 0) > 0
        r.currencyCode = String(describing: cur.country.id)
        r.monthlyWage = p.monthlyWage
        r.cityPay = e.staffCityPay(companyID: companyID, staffID: employeeID)
        r.fairPay = s?.fairPay
        r.underpaid = s?.underpaid ?? false
        r.requestTopic = talk.flatMap { $0.isRequest ? $0.proposal.topic.title.lowercased() : nil }
        r.expected = min(max(p.expectedPerformance / 100, 0), 1)
        r.delivers = min(max(p.performance / 100, 0), 1)
        r.verdict = p.verdict
        r.outlook = StaffProfile.courseOutlook(performance: p.performance)
        r.performanceNote = p.performanceNote
        r.openPromises = open.map { x in
            let due: Bool = x.status == "Due"
            let risk: Bool = x.waits == 0 && (due || x.dueWeek - week <= 4)
            return Promise(id: x.id, text: x.text, dueText: due ? "Due now" : GameCalendar.dateString(week: x.dueWeek), due: due, canWait: x.patienceLeft > 0, atRisk: risk)
        }
        r.brokenPromises = broken.map { BrokenPromise(id: $0.id, text: $0.text, consequence: $0.consequence, status: $0.status.rawValue) }
        if let pr = s?.problem, let t = StaffProfile.problemText[pr] { r.problemText = "Problem: this person \(t)." }
        if let n = s?.noticeWeeks, n > 0 { r.noticeLine = "Working their notice: \(n) week\(n == 1 ? "" : "s") left." }
        r.moodBad = (s?.mood.bad ?? p.moodBad).map(Self.cap)
        r.moodGood = (s?.mood.good ?? p.moodGood).map(Self.cap)
        if let s {
            if s.feedback.enoughToJudge {
                r.workLines = s.feedback.observations.enumerated().map { WorkLine(id: "\($0.offset)", aspect: $0.element.aspect, text: $0.element.text, good: $0.element.good) }
            } else {
                r.workSummary = s.feedback.summary
            }
            r.disengaged = s.disengaged
            r.learned = s.skillGainedSinceStart
            r.canTalk = s.problem != nil
            r.severance = s.severance
            r.documented = s.dismissalDocumented
            r.compensationLow = s.compensationRange.lowerBound
            r.compensationHigh = s.compensationRange.upperBound
            r.courses = s.courses.map { Course(id: $0.id, name: $0.name, cost: $0.cost, benefit: $0.benefit, size: $0.size) }
        }
        r.extras = e.staffTermsUnlocked(companyID: companyID)
        r.says = talk.flatMap { $0.isRequest && !$0.reason.isEmpty ? $0.reason : nil }
        r.skillText = skillText(p.skillStars)
        r.hours = HireWords.hoursNumber(p.lastWeekHours ?? p.hoursPerWeek)
        r.hoursLabel = p.lastWeekHours == nil ? "hours a week" : "hours, last 7 days"
        r.contractLine = contractLine(type: p.contract?.typeLabel ?? "Permanent", warnings: s?.warnings ?? 0)
        r.duties = [Duty(id: nil, name: "No extra duty", effect: "")] + roles.filter { !$0.isCore && ($0.id != p.role || $0.id == p.duty) }.map { Duty(id: $0.id, name: $0.name, effect: $0.effect, taken: $0.filled && $0.id != p.duty) }
        r.contractRows = contractRows(p, s)
        r.historyRows = historyRows(s?.contract?.history ?? [])
        r.companyName = co.name
        r.female = PeoplePronoun.of(face: e.state.people[employeeID]?.faceKey, name: p.name) == .she
        r.weeks = weeks
        r.skillStars = p.skillStars
        r.skillWord = Words.level(p.performance, scale: .quality)
        r.warnings = s?.warnings ?? 0
        r.claimAfterWeeks = e.unfairClaimAfterWeeks(companyID: companyID)
        r.noticeLeft = max(0, s?.noticeWeeks ?? 0)
        r.raiseToStay = e.raiseToStay(companyID: companyID, staffID: employeeID)
        r.problemKey = s?.problem
        for other in e.state.staff(of: co) where other.id != employeeID && other.noticeWeeks == 0 {
            let held: String = other.str("duty").isEmpty ? other.role : other.str("duty")
            if let name = e.state.people[other.id]?.name { r.holders[held] = HireWords.first(name) }
        }
        if let c = s?.contract {
            r.partTime = c.workingPercent < 100
            r.startedText = GameCalendar.dateString(week: c.startWeek)
            r.contractHours = c.contractedHoursPerWeek
            r.noticeFromYou = c.employerNoticeWeeks
            r.noticeFromThem = c.resignationNoticeWeeks
        }
        if let s { r.recordRows = recordRows(s, p, cur, week: week, extras: r.extras).filter { $0.id != "warnings" } }
        return r
    }

    static func payGap(_ pay: Double, city: Double) -> String {
        guard city > 0 else { return "" }
        let percent: Int = Int(((pay / city - 1) * 100).rounded())
        if percent == 0 { return "At the city average pay" }
        let size: String = Figures.percentPoints(Double(abs(percent)), decimals: 0)
        return size + (percent < 0 ? " less than the city average pay" : " more than the city average pay")
    }

    static func cap(_ t: String) -> String { String(t.prefix(1).uppercased() + t.dropFirst()) }

    private static func contractRows(_ p: WorkerProfile, _ s: StaffProfile.Profile?) -> [InfoRow] {
        if let c = s?.contract {
            var rows: [InfoRow] = [
                InfoRow(id: "type", label: "Type", value: c.typeLabel, sub: c.payBasisLabel),
                InfoRow(id: "working", label: "Working", value: HireWords.percentText(c.workingPercent), sub: HireWords.hours(c.contractedHoursPerWeek)),
                InfoRow(id: "started", label: "Started", value: GameCalendar.dateString(week: c.startWeek), sub: "")
            ]
            if let end = c.endWeek { rows.append(InfoRow(id: "ends", label: "Ends", value: GameCalendar.dateString(week: end), sub: "")) }
            if !c.seasonText.isEmpty { rows.append(InfoRow(id: "season", label: "Season", value: c.seasonText, sub: c.onSeason ? "On season now" : "Off season now")) }
            rows.append(InfoRow(id: "notice", label: "Notice", value: "", sub: noticeText(quit: c.resignationNoticeWeeks, dismissal: c.employerNoticeWeeks)))
            return rows
        }
        if let c = p.contract {
            return [InfoRow(id: "type", label: c.typeLabel, value: HireWords.percentText(c.workingPercent), sub: c.endWeek.map { "Ends " + GameCalendar.dateString(week: $0) } ?? "")]
        }
        return []
    }

    static func historyRows(_ history: [ContractHistory.Entry]) -> [InfoRow] {
        history.suffix(4).reversed().enumerated().map { item -> InfoRow in
            let h: ContractHistory.Entry = item.element
            let date: String = GameCalendar.dateString(week: h.week)
            let hired: Bool = h.kind == "hired"
            return InfoRow(id: "h\(item.offset)", label: hired ? "Hired" : date, value: hired ? date : "", sub: h.text)
        }
    }

    private static func recordRows(_ s: StaffProfile.Profile, _ p: WorkerProfile, _ cur: Currency, week: Int, extras: Bool) -> [InfoRow] {
        let raise: String = raiseAge(s.lastRaiseWeek.map { week - $0 })
        var rows: [InfoRow] = [
            InfoRow(id: "raise", label: "Last raise", value: raise, sub: ""),
            InfoRow(id: "hours", label: "Hours worked", value: "\(Int(saturating: p.hoursWorked.rounded()))", sub: "In all, since they started")
        ]
        if extras, let plan = s.bonusPlan {
            rows.append(InfoRow(id: "bonus", label: "Bonus plan", value: plan, sub: s.bonusPaidThisYear > 0 ? "\(cur.compact(s.bonusPaidThisYear)) paid this year" : "Nothing paid yet this year"))
        }
        if extras, !s.perks.isEmpty {
            rows.append(InfoRow(id: "perks", label: "Perks", value: s.perks.joined(separator: ", "), sub: "Worth about \(cur.compact(s.perksWorth)) a month to them, counted as pay"))
        }
        if extras, !s.expenses.isEmpty {
            rows.append(InfoRow(id: "expenses", label: "Expenses paid", value: s.expenses.joined(separator: ", "), sub: ""))
        }
        rows.append(InfoRow(id: "warnings", label: "Written warnings", value: "\(s.warnings)", sub: s.dismissalDocumented ? "Enough on file to let them go for cause" : ""))
        return rows
    }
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
        let asking: Bool = s.requestTopic == "pay rise" && !s.onNotice
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleCutout(face: faceName, name: s.name, height: 240, leaving: s.onNotice)
            PeopleHeadline(title: asking ? WorkerProfileSummary.requestTitle(s.firstName) : s.firstName, line: subline(s))
            PeopleFigures(figures: asking ? requestFigures(s, cur) : figures(s, cur))
            if let line = s.noticeLine { Text(line).mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            if let line = s.problemText { Text(line).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            moodBar(s)
            if let says = s.says { PeopleSays(text: says, name: s.firstName) }
            if !asking {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.s) { mainButtons }
                    VStack(spacing: MB.Space.s) { mainButtons }
                }
            }
            if !s.openPromises.isEmpty || !s.brokenPromises.isEmpty { promises(s) }
            if asking { requestRows(s, cur) } else { rows(s) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func moodBar(_ s: WorkerProfileSummary) -> some View {
        let tint: Color = s.moodWord == "Leaving" ? MB.loss : (s.moodWord == "Happy" || s.moodWord == "Content" ? MB.gain : MB.caution)
        let word: String = WorkerProfileSummary.moodLabel(s.moodWord, wantsPay: s.underpaid || s.requestTopic == "pay rise")
        return Button { MBHaptics.play(.tick); onStep(.doing) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text("Mood").mbText(.body)
                    Spacer(minLength: MB.Space.s)
                    Text(word).mbText(.name)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                MBProgressBar(fraction: s.mood ?? 0, tint: tint, height: 6)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mood, \(word). How \(s.pronoun.subject) is doing")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("worker-doing")
    }

    private func requestFigures(_ s: WorkerProfileSummary, _ cur: Currency) -> [PeopleFigure] {
        var out: [PeopleFigure] = [PeopleFigure(id: "worker-pay", value: cur.amount(s.monthlyWage), caption: "a month", tint: MB.caution)]
        if let city = s.cityPay { out.append(PeopleFigure(id: "worker-city", value: cur.amount(city), caption: "city average")) }
        return out
    }

    private func requestRows(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        MBRowStack(inset: 0) {
            PeopleLink(icon: nil, title: "Raise \(s.pronoun.owner) pay", note: s.fairPay.map { "People this good get \(cur.amount($0))" } ?? "Hear what \(s.pronoun.subject) asks",
                       id: "worker-raise", action: onRaise)
            if let c = s.courses.first {
                PeopleLink(icon: nil, title: "Send \(s.pronoun.object) on a course", value: cur.amount(c.cost), note: c.name, id: "worker-duty") { onStep(.course) }
            }
            PeopleLink(icon: nil, title: "Talk about it", note: "Hours, promises, notice", id: "worker-discuss", action: onDiscuss)
            PeopleLink(icon: nil, title: "Let \(s.pronoun.object) go", note: WorkerProfileSummary.weeksWords(s.noticeFromYou) + " notice", id: "worker-details") { onStep(.record) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("worker-more")
    }

    private func subline(_ s: WorkerProfileSummary) -> String {
        let base: String = WorkerProfileSummary.line(role: s.roleName, weeks: s.weeks, underpaid: s.underpaid, duty: nil)
        guard !s.underpaid, ["Unhappy", "Mixed", "Leaving"].contains(s.moodWord), let reason = s.moodBad.first else { return base }
        return base + " " + reason + "."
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
                PeopleLink(icon: .chartUp, title: s.courses.isEmpty ? "Give an extra duty" : "Send on a course", value: s.dutyName ?? "",
                           note: s.courses.isEmpty ? "No extra pay" : "Or give an extra duty", id: "worker-duty") {
                    onStep(s.courses.isEmpty ? .duty : .course)
                }
            }
            PeopleLink(icon: .document, title: "Contract and warnings", note: s.contractLine, id: "worker-details") { onStep(.record) }
            PeopleLink(icon: .eye, title: "Full report", note: "What comes next", id: "worker-report") { onStep(.report) }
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

struct CourseNews: Equatable {
    var course: String
    var result: String
    var poached: Bool
    var first: String
    var face: String?
    var role: String
    var company: String
    var pronoun: PeoplePronoun

    var title: String {
        if poached { return "A competitor hired \(first)" }
        if result.hasPrefix("Nothing") || result.hasPrefix("No noticeable") { return "\(first) learned nothing new" }
        return result.hasPrefix("Small") ? "\(first) got a little better" : "\(first) got better"
    }

    var line: String {
        poached ? "The course went really well, and \(pronoun.subject) got a new job. \(pronoun.Owner) place at \(company) is empty."
            : "\(course): \(result.prefix(1).lowercased() + result.dropFirst())."
    }
}

struct WorkerExtraStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var step: WorkerProfileSheet.Step
    var go: (WorkerProfileSheet.Step) -> Void
    var hire: () -> Void
    @State private var course: String?
    @State private var short: String?
    @State private var news: CourseNews?

    var body: some View {
        if let news {
            result(news)
        } else if let e = store.engine, let co = e.state.company(companyID), let s = store.workerSummary(companyID: companyID, employeeID: employeeID) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if s.duties.count > 1 && !s.courses.isEmpty {
                    MBSegmented(selection: Binding<WorkerProfileSheet.Step>(get: { step }, set: { go($0) }), items: [.duty, .course],
                                title: { $0 == .duty ? "Extra duty" : "Course" }, style: .tabs, label: "Course or extra duty",
                                identifier: { $0 == .duty ? "worker-tab-duty" : "worker-course" })
                }
                if step == .duty { duty(s) } else { courses(s, e, co) }
            }
        } else {
            WorkerGone()
        }
    }

    private func result(_ n: CourseNews) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleCutout(face: n.face, name: n.first, height: 220)
            PeopleHeadline(title: n.title, line: n.line)
            if n.poached {
                PeopleWideButton(title: "Hire a \(n.role.lowercased())", id: "worker-course-hire", action: hire)
            } else {
                PeopleWideButton(title: "Done", id: "worker-course-done") { news = nil; go(.profile) }
            }
        }
    }

    @ViewBuilder private func duty(_ s: WorkerProfileSummary) -> some View {
        PeopleHeadline(title: "What else should \(s.firstName) do?", line: "Tap a job to give it to \(s.firstName). It is free, and you can change it any day.")
        if s.onNotice {
            Text("\(s.firstName) is leaving, so a new duty will not help.").mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true)
        }
        VStack(spacing: 0) {
            ForEach(s.duties) { (d: WorkerProfileSummary.Duty) in
                Button { set(d) } label: { dutyRow(d, s) }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityAddTraits(d.id == s.dutyID ? .isSelected : [])
                    .accessibilityIdentifier("worker-duty-\(d.id ?? "none")")
                MBHairline()
            }
        }
    }

    private func dutyRow(_ d: WorkerProfileSummary.Duty, _ s: WorkerProfileSummary) -> some View {
        let chosen: Bool = d.id == s.dutyID
        let line: String = d.id == nil ? "\(s.firstName) only does \(s.pronoun.owner) own work." : d.effect
        let holder: String? = d.id.flatMap { s.holders[$0] }
        return HStack(alignment: .center, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(d.name).mbText(.name).fixedSize(horizontal: false, vertical: true)
                if !line.isEmpty { Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                if let holder, !chosen {
                    Text("\(holder) does this now, and two do not help more.").mbText(.caption, color: MB.brass).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MB.Space.s)
            if chosen { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }
        }
        .padding(.vertical, MB.Space.m)
        .padding(.horizontal, MB.Space.s)
        .frame(minHeight: MB.Space.row)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(chosen ? MB.well : Color.clear))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func set(_ d: WorkerProfileSummary.Duty) {
        let cid = companyID, eid = employeeID
        let id: String? = d.id
        let ok: Bool = store.act { $0.setDuty(companyID: cid, employeeID: eid, duty: id) } ?? false
        if ok { store.show(id == nil ? "No extra duty now." : "Done. Extra duty: \(d.name.lowercased()).", tone: "good") }
        else { MBHaptics.play(.refuse); store.show("This job cannot be given. The person has left, or this business does not have that job.", tone: "warn") }
    }

    static func benefit(_ size: String) -> String {
        let word: String = size.hasPrefix("Large") ? "large" : size.hasPrefix("Solid") ? "solid" : "small"
        return "A \(word) boost, if it works."
    }

    private func picture(_ index: Int, _ e: GameEngine, _ co: Company) -> MBArtKey? {
        let ids: [String] = e.tradeInfo(companyID: co.id)?.equipment.map(\.id) ?? []
        guard !ids.isEmpty else { return nil }
        return TradeArt.equipment(ids[index % ids.count], tradeID: co.type)
    }

    @ViewBuilder private func courses(_ s: WorkerProfileSummary, _ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let single: Bool = s.courses.count == 1
        let chosen: WorkerProfileSummary.Course? = single ? s.courses.first : s.courses.first { $0.id == course }
        if !single {
            PeopleHeadline(title: "What should \(s.firstName) learn?", line: "Tap a course to choose it. \(s.pronoun.Owner) skill is \(s.skillText) now.")
        }
        ForEach(Array(s.courses.enumerated()), id: \.element.id) { index, c in
            Button { MBHaptics.play(.select); course = c.id; short = nil } label: {
                courseCard(c, cur, picture: picture(index, e, co), chosen: !single && chosen?.id == c.id)
            }
            .buttonStyle(MBPressStyle())
            .disabled(single)
            .accessibilityAddTraits(chosen?.id == c.id ? .isSelected : [])
            .accessibilityIdentifier("worker-course-\(c.id)")
        }
        if single {
            PeopleFigures(figures: [
                PeopleFigure(id: "worker-course-cost", value: cur.amount(s.courses[0].cost), caption: "paid once"),
                PeopleFigure(id: "worker-course-skill", value: s.skillText,
                             caption: "\(s.pronoun.owner) skill now" + (s.outlook == .worthwhile ? "" : ", little left to learn")),
            ])
        }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("What can go wrong").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            PeopleReason(text: "It may change nothing", good: false)
            PeopleReason(text: "A competitor may hire \(s.pronoun.object) away", note: "Only if it goes really well.", good: false)
        }
        if let c = chosen {
            if let short { Text(short).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            PeopleWideButton(title: "Pay \(cur.amount(c.cost))", disabled: s.outlook == .nothingToGain || short != nil, id: "worker-course-pay") { send(c, s) }
        }
    }

    private func courseCard(_ c: WorkerProfileSummary.Course, _ cur: Currency, picture: MBArtKey?, chosen: Bool) -> some View {
        HStack(alignment: .center, spacing: MB.Space.l) {
            if let picture {
                MBArt(picture)
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(c.name).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                Text(Self.benefit(c.size)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Text(cur.amount(c.cost)).mbText(.rowFigure)
            }
            Spacer(minLength: 0)
            if chosen { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }
        }
        .padding(MB.Space.s)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(chosen ? MB.well : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(chosen ? MB.brass : Color.clear, lineWidth: 2))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func send(_ c: WorkerProfileSummary.Course, _ s: WorkerProfileSummary) {
        let cid = companyID, eid = employeeID
        let face: String? = store.engine?.state.people[eid]?.faceKey
        let r: StaffProfile.CourseResult? = store.act { $0.sendOnCourse(companyID: cid, staffID: eid, courseID: c.id) }
        switch r {
        case .done(let msg, _, let poached)?:
            news = CourseNews(course: c.name, result: msg, poached: poached, first: s.firstName, face: face, role: s.roleName,
                              company: s.companyName, pronoun: s.pronoun)
        case .cash?: MBHaptics.play(.refuse); short = "Not enough cash for \(c.name)."
        case nil: break
        default: MBHaptics.play(.refuse); short = "This course is not available now."
        }
    }
}

struct PeopleReason: View {
    var text: String
    var note: String? = nil
    var good: Bool
    var serious = false

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            MBIconView(serious ? .warning : good ? .plus : .minus, size: MB.Icon.m, color: serious ? MB.loss : good ? MB.gain : MB.caution)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(text).mbText(.name).fixedSize(horizontal: false, vertical: true)
                if let note { Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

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
            store.show("They no longer work here.", tone: "warn")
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
                    PeopleHeadline(title: WorkerProfileSummary.doingTitle(first: s.firstName, weeksLeft: s.noticeLeft, waits: waits, mood: s.moodWord,
                                                                         verdict: s.verdict, s.pronoun))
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
                skill(s)
                MBRowStack {
                    if s.canTalk && move != .talkProblem {
                        PeopleLink(icon: .feedback, title: WorkerProfileSummary.problemButton(s.problemKey), value: "Helps half the time", id: "worker-talk") { problem() }
                    }
                    PeopleLink(icon: .list, title: "How the work goes",
                               value: WorkerProfileSummary.workValue(s.workLines.filter { !$0.good }.count, total: s.workLines.count), id: "worker-work") { go(.work) }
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
                Text("Nothing stands out.").mbText(.caption, color: MB.inkSoft)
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
                Text(WorkerProfileSummary.verdictPlain(s.verdict) + " \(s.pronoun.Owner) skill is \(s.skillText).")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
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
                    PeopleHeadline(title: title(s))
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

    private func title(_ s: WorkerProfileSummary) -> String {
        if s.workLines.isEmpty { return "Too early to say" }
        return s.workLines.allSatisfy(\.good) ? "\(s.pronoun.Subject) does the work well" : "Some things need work"
    }
}
