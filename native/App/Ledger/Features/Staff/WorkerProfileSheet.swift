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
    }

    struct Course: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var cost: Double
        var benefit: String
    }

    struct Duty: Equatable, Sendable, Identifiable {
        var id: String?
        var name: String
        var effect: String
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
    var isNew = false
    var onNotice = false
    var currencyCode = ""
    var monthlyWage = 0.0
    var cityPay: Double?
    var payLine = ""
    var requestTopic: String?
    var expected = 0.0
    var delivers = 0.0
    var meets = false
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
    var skillWord = ""
    var hours = 0
    var hoursLabel = ""

    static func skillText(_ stars: Int) -> String { "\(stars) of \(StaffProfile.topStars)" }
    var contractLine = ""

    static func moodNote(word: String, reason: String?) -> String {
        guard let reason, ["Unhappy", "Mixed", "Leaving"].contains(word) else { return word }
        return cap(reason)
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
        let basis: String = p.payBasis == "fix" ? "Fixed salary" : "Paid by the hour"
        let contract: String = (p.contract?.typeLabel ?? "Permanent") + (p.contract.map { ", " + HireWords.percentText($0.workingPercent) } ?? "")
        let weeks: Int = p.weeksEmployed
        var r = WorkerProfileSummary()
        r.exists = true
        r.name = p.name
        r.firstName = HireWords.first(p.name)
        r.face = e.state.people[employeeID]?.faceKey.map { MBArtKey.face($0) }
        r.roleName = p.roleName
        r.tenureText = weeks >= 52 ? String(format: "%.1f years here", Double(weeks) / 52) : "\(weeks.weeksText) here"
        r.dutyID = p.duty
        r.dutyName = p.duty.map { id in roles.first { $0.id == id }?.name ?? id }
        r.mood = MoodScale.value(word)
        r.moodWord = word
        r.isNew = weeks < 4
        r.onNotice = (s?.noticeWeeks ?? 0) > 0
        r.currencyCode = String(describing: cur.country.id)
        r.monthlyWage = p.monthlyWage
        r.cityPay = e.staffCityPay(companyID: companyID, staffID: employeeID)
        r.payLine = "\(basis) \u{00B7} \(Int(saturating: p.hoursPerWeek.rounded())) h a week \u{00B7} \(contract)"
        r.requestTopic = talk.flatMap { $0.isRequest ? $0.proposal.topic.title.lowercased() : nil }
        r.expected = min(max(p.expectedPerformance / 100, 0), 1)
        r.delivers = min(max(p.performance / 100, 0), 1)
        r.meets = p.meetsExpectation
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
                r.workLines = s.feedback.observations.enumerated().map { WorkLine(id: "\($0.offset)", aspect: $0.element.aspect, text: $0.element.text) }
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
            r.courses = s.courses.map { Course(id: $0.id, name: $0.name, cost: $0.cost, benefit: $0.benefit) }
        }
        r.extras = e.staffTermsUnlocked(companyID: companyID)
        r.says = talk.flatMap { $0.isRequest && !$0.reason.isEmpty ? $0.reason : nil }
        r.skillText = skillText(p.skillStars)
        r.skillWord = StaffProfile.band(p.performance)
        r.hours = Int(saturating: (p.lastWeekHours ?? p.hoursPerWeek).rounded())
        r.hoursLabel = p.lastWeekHours == nil ? "a week" : "last week"
        r.contractLine = contractLine(type: p.contract?.typeLabel ?? "Permanent", warnings: s?.warnings ?? 0)
        r.duties = [Duty(id: nil, name: "No extra duty", effect: "")] + roles.filter { !$0.isCore }.map { Duty(id: $0.id, name: $0.name, effect: $0.effect) }
        r.contractRows = contractRows(p, s)
        if let s { r.recordRows = recordRows(s, p, cur, week: week, extras: r.extras) }
        return r
    }

    static func payGap(_ pay: Double, city: Double) -> String {
        guard city > 0 else { return "" }
        let percent: Int = Int(((pay / city - 1) * 100).rounded())
        if percent == 0 { return "At the city average" }
        let size: String = Figures.percentPoints(Double(abs(percent)), decimals: 0)
        return size + (percent < 0 ? " below the city" : " above the city")
    }

    private static func cap(_ t: String) -> String { String(t.prefix(1).uppercased() + t.dropFirst()) }

    private static func contractRows(_ p: WorkerProfile, _ s: StaffProfile.Profile?) -> [InfoRow] {
        if let c = s?.contract {
            var rows: [InfoRow] = [
                InfoRow(id: "type", label: "Type", value: c.typeLabel, sub: c.payBasisLabel),
                InfoRow(id: "working", label: "Working", value: HireWords.percentText(c.workingPercent), sub: HireWords.hours(c.contractedHoursPerWeek)),
                InfoRow(id: "started", label: "Started", value: GameCalendar.dateString(week: c.startWeek), sub: "")
            ]
            if let end = c.endWeek { rows.append(InfoRow(id: "ends", label: "Ends", value: GameCalendar.dateString(week: end), sub: "")) }
            if !c.seasonText.isEmpty { rows.append(InfoRow(id: "season", label: "Season", value: c.seasonText, sub: c.onSeason ? "On season now" : "Off season now")) }
            rows.append(InfoRow(id: "notice", label: "Notice", value: "\(HireWords.weeksText(c.resignationNoticeWeeks)) from them", sub: "From you: \(String(format: "%g", c.employerNoticeWeeks)) weeks without cause"))
            for (n, h) in c.history.suffix(4).reversed().enumerated() {
                rows.append(InfoRow(id: "h\(n)", label: h.text, value: GameCalendar.dateString(week: h.week), sub: ""))
            }
            return rows
        }
        if let c = p.contract {
            return [InfoRow(id: "type", label: c.typeLabel, value: HireWords.percentText(c.workingPercent), sub: c.endWeek.map { "Ends " + GameCalendar.dateString(week: $0) } ?? "")]
        }
        return []
    }

    private static func recordRows(_ s: StaffProfile.Profile, _ p: WorkerProfile, _ cur: Currency, week: Int, extras: Bool) -> [InfoRow] {
        let raise: String = s.lastRaiseWeek.map { "\(max(0, week - $0)) weeks ago" } ?? "never"
        var rows: [InfoRow] = [
            InfoRow(id: "raise", label: "Last raise", value: raise, sub: s.underpaid ? "Paid less than the job usually pays" : ""),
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

struct WorkerProfileSheet: View {
    enum Step: Hashable { case profile, course, duty, record, doing }

    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    var companyID: Int
    var employeeID: Int
    @State private var step = Step.profile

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

    private func go(_ s: Step) {
        withAnimation(MBMotion.fade) { step = s }
    }

    var body: some View {
        ZStack {
            switch step {
            case .profile:
                WorkerProfileBody(companyID: companyID, employeeID: employeeID, onDiscuss: { discuss(nil) }, onRaise: { discuss(.payRise) }, onHome: showHome, onStep: go)
                    .transition(.opacity)
            case .course:
                stepPage { WorkerCourseStep(companyID: companyID, employeeID: employeeID, back: { go(.profile) }) }
            case .duty:
                stepPage { WorkerDutyStep(companyID: companyID, employeeID: employeeID, back: { go(.profile) }) }
            case .record:
                stepPage { WorkerRecordStep(companyID: companyID, employeeID: employeeID, onGone: dismiss) }
            case .doing:
                stepPage { WorkerDoingStep(companyID: companyID, employeeID: employeeID) }
            }
        }
        .animation(MBMotion.fade, value: step)
    }

    private func stepPage<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Button("Profile") { go(.profile) }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityLabel("Back to the profile")
            content()
        }
        .transition(.opacity)
    }
}

struct WorkerCourseStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var back: () -> Void
    @State private var course: String?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let s = store.summary("worker.\(companyID).\(employeeID)", { WorkerProfileSummary.make($0, companyID: companyID, employeeID: employeeID) }) {
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MBRowStack {
                    ForEach(s.courses) { c in
                        Button { MBHaptics.play(.select); course = c.id } label: {
                            MBRow(title: c.name, subtitle: c.benefit) {
                                MBMoney(amount: c.cost, currency: cur, role: .rowFigure, kind: .cost)
                            }
                            .overlay(alignment: .leading) {
                                if course == c.id { Capsule().fill(MB.brass).frame(width: 2) }
                            }
                        }
                        .buttonStyle(MBRowButtonStyle())
                    }
                }
                if let c = s.courses.first(where: { $0.id == course }) {
                    Text("It may also change nothing, and a good result may tempt a competitor to poach them.").mbText(.caption, color: MB.caution)
                    Button("Pay \(cur.compact(c.cost))") { send(c) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("worker-course-pay")
                }
            }
        }
    }

    private func send(_ c: WorkerProfileSummary.Course) {
        let cid = companyID, eid = employeeID
        let r: StaffProfile.CourseResult? = store.act { $0.sendOnCourse(companyID: cid, staffID: eid, courseID: c.id) }
        switch r {
        case .done(let msg)?: store.show("\(c.name): \(msg).", tone: "good")
        case .cash?: MBHaptics.play(.refuse); store.show("Not enough cash for \(c.name).", tone: "warn")
        case nil: break
        default: MBHaptics.play(.refuse); store.show("That course is not available.", tone: "warn")
        }
        back()
    }
}

struct WorkerDutyStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var back: () -> Void

    var body: some View {
        if let s = store.summary("worker.\(companyID).\(employeeID)", { WorkerProfileSummary.make($0, companyID: companyID, employeeID: employeeID) }) {
            MBRowStack {
                ForEach(s.duties) { d in
                    Button { set(d.id) } label: {
                        MBRow(title: d.name, subtitle: d.effect.isEmpty ? nil : d.effect) {
                            if d.id == s.dutyID { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        }
    }

    private func set(_ id: String?) {
        let cid = companyID, eid = employeeID
        let ok: Bool = store.act { $0.setDuty(companyID: cid, employeeID: eid, duty: id) } ?? false
        if ok { store.show(id == nil ? "No extra duty now." : "Duty set. They work it from your office where needed.", tone: "good") }
        else { MBHaptics.play(.refuse); store.show("That duty cannot be given now: there may be no free place.", tone: "warn") }
        back()
    }
}

struct WorkerProfileBody: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var onDiscuss: () -> Void
    var onRaise: () -> Void
    var onHome: () -> Void = {}
    var onStep: (WorkerProfileSheet.Step) -> Void = { _ in }

    static func standard(_ value: Double, beside other: Double) -> String {
        let word: String = Words.level(value * 100, scale: .quality)
        guard word == Words.level(other * 100, scale: .quality) else { return word }
        return "\(word), \(Int((value * 100).rounded())) of 100"
    }

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let s = store.summary("worker.\(companyID).\(employeeID)", { WorkerProfileSummary.make($0, companyID: companyID, employeeID: employeeID) }), s.exists {
            content(s, e.currency(for: co))
                .transition(.opacity)
        } else {
            WorkerGone()
        }
    }

    private func content(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            face(s)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(s.firstName).mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("\(s.roleName), \(s.tenureText)" + (s.dutyName.map { ". Duty: " + $0 } ?? "") + (s.isNew ? ". New this month" : ""))
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            figures(s, cur)
            mood(s)
            WorkerHomeBlock(companyID: companyID, employeeID: employeeID, open: onHome)
            if let line = s.noticeLine { Text(line).mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            if let line = s.problemText { Text(line).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            if let says = s.says { bubble(says, name: s.firstName) }
            if let topic = s.requestTopic {
                Text("\(s.firstName) has asked about \(topic)").mbText(.name).fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) { mainButtons }
                VStack(spacing: MB.Space.s) { mainButtons }
            }
            if !s.openPromises.isEmpty || !s.brokenPromises.isEmpty { promises(s) }
            rows(s)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func face(_ s: WorkerProfileSummary) -> some View {
        if let key = s.face {
            MBArt(key, contentMode: .fit)
                .frame(height: 260)
                .frame(maxWidth: .infinity)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.75), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .saturation(s.onNotice ? 0 : 1)
                .accessibilityLabel(s.name)
        } else {
            MBPortrait(face: nil, name: s.name, mood: nil, size: .hero, label: s.name, ring: .none, state: s.onNotice ? .leaving : .rest)
                .frame(maxWidth: .infinity)
        }
    }

    private func figures(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { figureList(s, cur) }
            VStack(alignment: .leading, spacing: MB.Space.m) { figureList(s, cur) }
        }
    }

    @ViewBuilder private func figureList(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        figure(cur.compact(s.monthlyWage), s.cityPay.map { "a month, average \(cur.compact($0))" } ?? "a month",
               low: s.cityPay.map { s.monthlyWage < $0 * 0.95 } ?? false)
            .accessibilityIdentifier("worker-pay")
        figure(s.skillText, "skill", low: !s.meets)
        figure("\(s.hours) h", s.hoursLabel, low: false)
    }

    private func figure(_ value: String, _ label: String, low: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure, color: low ? MB.caution : MB.ink).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func mood(_ s: WorkerProfileSummary) -> some View {
        let note: String = WorkerProfileSummary.moodNote(word: s.moodWord, reason: s.moodBad.first)
        let tint: Color = s.moodWord == "Leaving" ? MB.loss : (s.moodWord == "Happy" || s.moodWord == "Content" ? MB.gain : MB.caution)
        return VStack(spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Mood").mbText(.body)
                Spacer(minLength: MB.Space.s)
                Text(note).mbText(.name).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
            }
            MBProgressBar(fraction: s.mood ?? 0, tint: tint, height: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mood, \(note)")
    }

    private func bubble(_ text: String, name: String) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: MB.Radius.card, bottomLeadingRadius: MB.Radius.tick,
                                           bottomTrailingRadius: MB.Radius.card, topTrailingRadius: MB.Radius.card, style: .continuous)
        return Text(text)
            .mbText(.body, color: MB.picturePlate)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(MB.paper))
            .accessibilityLabel("\(name) says: \(text)")
    }

    @ViewBuilder private var mainButtons: some View {
        Button { onDiscuss() } label: { Text("Talk").frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("worker-discuss")
        Button { onRaise() } label: { Text("Give a raise").frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("worker-raise")
    }

    private func rows(_ s: WorkerProfileSummary) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            MBRowStack(inset: 0) {
                if s.canTalk { row(.warning, "Talk about the problem", "It may help, or it is noted", id: "worker-talk") { talk() } }
                if !s.courses.isEmpty { row(.chartUp, "Send on a course", "They may get better at the job", id: "worker-course") { onStep(.course) } }
                if s.duties.count > 1 { row(.list, "Give an extra duty", s.dutyName ?? "No extra duty now", id: "worker-duty") { onStep(.duty) } }
                row(.document, "Contract and warnings", s.contractLine, id: "worker-details") { onStep(.record) }
                row(.stats, "How they are doing", s.meets ? "Meets what the pay asks" : "Below what the pay asks", id: "worker-doing") { onStep(.doing) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("worker-more")
    }

    private func row(_ icon: MBIcon, _ title: String, _ detail: String, id: String, action: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); action() } label: {
            MBRow(title: title, subtitle: detail, chevron: true, leading: {
                MBIconView(icon, size: MB.Icon.m, color: MB.brass)
            }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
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

    private func talk() {
        let cid = companyID, eid = employeeID
        let ok = store.act { $0.talkToStaff(companyID: cid, staffID: eid) } ?? nil
        store.show(ok == true ? "The talk helped: the problem is gone." : "The talk did not help. A warning is noted.", tone: ok == true ? "good" : "warn")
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

struct WorkerRecordStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int
    var onGone: () -> Void

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let s = store.summary("worker.\(companyID).\(employeeID)", { WorkerProfileSummary.make($0, companyID: companyID, employeeID: employeeID) }), s.exists {
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("Contract and warnings").mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(s.payLine).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if let city = s.cityPay {
                    Text(WorkerProfileSummary.payGap(s.monthlyWage, city: city)).mbText(.caption, color: s.monthlyWage < city * 0.95 ? MB.caution : MB.inkSoft)
                }
                MBRowStack(inset: 0) {
                    ForEach(s.contractRows + s.recordRows) { r in
                        MBRow(title: r.label, subtitle: r.sub.isEmpty ? nil : r.sub) {
                            Text(r.value).mbText(.caption, color: MB.ink)
                        }
                    }
                }
                Button { warn(s.firstName) } label: { Text("Written warning").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("worker-warn")
                MBHairline()
                letGo(s, cur)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            WorkerGone()
        }
    }

    private func warn(_ name: String) {
        let cid = companyID, eid = employeeID
        let worked = store.act { $0.warnStaff(companyID: cid, staffID: eid) } ?? nil
        if worked == nil { MBHaptics.play(.refuse); store.show("The warning could not be given now.", tone: "warn"); return }
        store.show(worked == true ? "The warning worked. \(name) has improved." : "Warning on file for \(name).", tone: worked == true ? "good" : "n")
    }

    private func letGo(_ s: WorkerProfileSummary, _ cur: Currency) -> some View {
        let range: String = " and win \(cur.compact(s.compensationLow)) to \(cur.compact(s.compensationHigh))"
        let risk: String = s.documented ? "Two warnings or theft are on file, so this is easy to defend." : "Nothing documented: they may claim unfair dismissal\(range)."
        let refusal: String? = store.engine?.teamPromiseRefusal(personID: employeeID)
        return VStack(spacing: MB.Space.m) {
            Text("Notice and severance of \(cur.amount(s.severance)) is paid. \(risk)")
                .mbText(.caption, color: s.documented ? MB.inkSoft : MB.caution)
                .fixedSize(horizontal: false, vertical: true)
            if let refusal, !s.documented {
                Text(refusal).mbText(.caption, color: MB.caution).accessibilityIdentifier("worker-promised")
            } else {
                MBConfirmButton(title: "Let \(s.firstName) go", doneTitle: "Let go", tone: .danger, identifier: "worker-letgo") { dismissStaff(s, cur) }
            }
        }
        .frame(maxWidth: .infinity)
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

struct WorkerDoingStep: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var employeeID: Int

    var body: some View {
        if let s = store.summary("worker.\(companyID).\(employeeID)", { WorkerProfileSummary.make($0, companyID: companyID, employeeID: employeeID) }), s.exists {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                expectation(s)
                MBHairline()
                reasons(s)
                MBHairline()
                work(s)
            }
        } else {
            WorkerGone()
        }
    }

    private func expectation(_ s: WorkerProfileSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBRow(title: "Expected") { Text(WorkerProfileBody.standard(s.expected, beside: s.delivers)).mbText(.rowFigure) }
            MBRow(title: "Delivers") { Text(WorkerProfileBody.standard(s.delivers, beside: s.expected)).mbText(.rowFigure, color: s.meets ? MB.gain : MB.caution) }
            MBRow(title: "Skill") { Text("\(s.skillText), \(s.skillWord.lowercased())").mbText(.rowFigure) }
            MBStatusPill(text: s.meets ? "Meets it" : "Falls short", state: s.meets ? .ok : .tight)
            if !s.performanceNote.isEmpty {
                Text(s.performanceNote).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reasons(_ s: WorkerProfileSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Why they feel this way").mbText(.cardTitle)
            if let t = s.problemText { Text(t).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            if let t = s.noticeLine { Text(t).mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            ForEach(s.moodBad, id: \.self) { reason($0, good: false) }
            ForEach(s.moodGood, id: \.self) { reason($0, good: true) }
            if s.moodBad.isEmpty && s.moodGood.isEmpty && s.problemText == nil {
                Text("Nothing stands out.").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reason(_ text: String, good: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            MBIconView(good ? .plus : .minus, size: MB.Icon.s, color: good ? MB.gain : MB.caution)
            Text(text).mbText(.body).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func work(_ s: WorkerProfileSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("How the work goes").mbText(.cardTitle)
            ForEach(s.workLines) { MBRow(title: $0.aspect, subtitle: $0.text) }
            if let t = s.workSummary { Text(t).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            if s.disengaged { Text("Seems to have lost interest in the work.").mbText(.caption, color: MB.caution) }
            if s.learned { Text("Has learned new things here.").mbText(.caption, color: MB.inkSoft) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
