import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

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
    var sinceRaise: Int?
    var late = 0
    var weeksToJudge = 0
    var noticeLeft = 0
    var raiseToStay: Double?
    var problemKey: String?
    var holders: [String: String] = [:]

    var pronoun: PeoplePronoun { female ? .she : .he }

    var roleLine: String { Self.line(role: roleName, weeks: weeks, underpaid: underpaid, duty: nil) + Self.raiseWords(sinceRaise, employed: weeks) }

    static func requestTitle(_ first: String) -> String { "\(first) would like more pay" }

    static func moodLabel(_ word: String, wantsPay: Bool) -> String { wantsPay ? "Wants more pay" : word }

    static func pageTitle(first: String, weeksLeft: Int, asked: Bool, underpaid: Bool, new: Bool, mood: String, verdict: WorkVerdict) -> String {
        if weeksLeft > 0 { return "\(first) leaves in \(HireWords.weeksText(weeksLeft))" }
        if asked { return requestTitle(first) }
        if underpaid { return "\(first) wants more pay" }
        if verdict == .below { return new ? "\(first) is new and still learning" : "\(first) is not there yet" }
        if mood == "Unhappy" { return "\(first) is unhappy" }
        return verdict == .better ? "\(first) does well" : "\(first) does the job"
    }

    static func workShort(_ lines: [WorkLine], late: Int) -> String {
        if lines.isEmpty { return "Too early to say" }
        var parts: [String] = []
        if lines.contains(where: { $0.aspect == "Speed" && $0.good }) { parts.append("quick") }
        if late > 0 { parts.append("late \(late == 1 ? "once" : late == 2 ? "twice" : "\(late) times")") }
        let other: Int = lines.filter { !$0.good && !($0.aspect == "Reliability" && late > 0) }.count
        if other > 0 { parts.append(other == 1 ? "1 thing to fix" : "\(other) things to fix") }
        return parts.isEmpty ? "All good" : cap(parts.joined(separator: ", "))
    }

    static func workTitle(_ lines: [WorkLine], _ p: PeoplePronoun) -> String {
        if lines.isEmpty { return "Too early to say" }
        if !lines.allSatisfy(\.good) { return "Some things need work" }
        let quick: Bool = lines.contains { $0.aspect == "Speed" } && lines.contains { $0.aspect == "Completed work" }
        return quick ? "\(p.Subject) is quick and finishes \(p.owner) work" : "\(p.Subject) does the work well"
    }

    static func raiseWords(_ weeks: Int?, employed: Int) -> String {
        if let weeks { return weeks > 52 ? " No raise for over a year." : "" }
        return employed > 52 ? " No raise for over a year." : ""
    }

    static func doingTitle(first: String, weeksLeft: Int, waits: Bool, mood: String, verdict: WorkVerdict, _ p: PeoplePronoun, new: Bool = false) -> String {
        if weeksLeft > 0 { return "\(first) leaves in \(HireWords.weeksText(weeksLeft))" }
        if new && verdict == .below { return "\(first) is new and still learning" }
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

    static func warningWords(_ warnings: Int) -> String {
        warnings == 0 ? "No warnings" : warnings == 1 ? "1 warning" : "\(warnings) warnings"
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
        r.sinceRaise = s?.lastRaiseWeek.map { week - $0 }
        r.late = e.personReport(companyID: companyID, personID: employeeID)?.facts.late ?? 0
        if let s, !s.feedback.enoughToJudge { r.weeksToJudge = max(1, WorkLog.minimumWeeks - s.feedback.weeksObserved) }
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
