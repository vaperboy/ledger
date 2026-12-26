import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct CourseNews: Equatable {
    var course: String
    var result: String
    var poached: Bool
    var first: String
    var face: String?
    var role: String
    var company: String
    var pronoun: PeoplePronoun
    var cost = ""
    var picture: MBArtKey? = nil

    var learnedNothing: Bool { result.hasPrefix("Nothing") || result.hasPrefix("No noticeable") }

    var title: String {
        if poached { return "A competitor hired \(first)" }
        if learnedNothing { return "\(first) learned nothing new" }
        return result.hasPrefix("Small") ? "\(first) got a little better" : "\(first) got better"
    }

    var line: String {
        poached ? "The course went really well, and \(pronoun.subject) got a new job. \(pronoun.Owner) place at \(company) is empty."
            : "\(course): \(result.prefix(1).lowercased() + result.dropFirst())."
    }

    var retry: String { "The \(cost) is spent. You may try again." }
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
                if s.duties.count > 1 && !s.courses.isEmpty {
                    MBTabPages(items: [WorkerProfileSheet.Step.duty, .course], selection: Binding<WorkerProfileSheet.Step>(get: { step }, set: { go($0) })) { (t: WorkerProfileSheet.Step) in
                        if t == .duty { duty(s) } else { courses(s, e, co) }
                    }
                } else if step == .duty {
                    duty(s)
                } else {
                    courses(s, e, co)
                }
            }
        } else {
            WorkerGone()
        }
    }

    private func result(_ n: CourseNews) -> some View {
        let cur: Currency? = store.engine.flatMap { e in e.state.company(companyID).map { e.currency(for: $0) } }
        let after: WorkerProfileSummary? = n.poached ? nil : store.workerSummary(companyID: companyID, employeeID: employeeID)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            banner(n)
            PeopleCutout(face: n.face, name: n.first, height: 220)
            PeopleHeadline(title: n.title, line: n.poached ? n.line : n.learnedNothing ? n.retry : after.map { $0.roleLine } ?? "")
            if let s = after, let cur {
                PeopleFigures(figures: [
                    PeopleFigure(id: "worker-pay", value: cur.amount(s.monthlyWage), caption: "a month" + (s.cityPay.map { ",\naverage \(cur.amount($0))" } ?? "")),
                    PeopleFigure(id: "worker-skill", value: s.skillText, caption: "skill,\n" + s.skillWord.lowercased(), tint: n.learnedNothing ? MB.ink : MB.gain),
                    PeopleFigure(id: "worker-hours", value: s.hours + " h", caption: s.hoursLabel.hasPrefix("hours a") ? "a week" : "last 7 days"),
                ])
            }
            if n.poached {
                PeopleWideButton(title: "Hire a \(n.role.lowercased())", id: "worker-course-hire", action: hire)
            } else {
                PeopleWideButton(title: "Done", id: "worker-course-done") { news = nil; go(.profile) }
            }
        }
    }

    private func banner(_ n: CourseNews) -> some View {
        HStack(spacing: MB.Space.m) {
            if let picture = n.picture {
                MBArt(picture)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
                    .accessibilityHidden(true)
            }
            Text("\(n.course): \(n.result.prefix(1).lowercased() + n.result.dropFirst()).").mbText(.name, color: MB.picturePlate)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(MB.Space.card)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.paper))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("worker-course-banner")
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
            let cash: Double = e.state.cash
            let tooLittle: Bool = c.cost > cash
            if tooLittle { warning(Self.shortWords(cur.amount(max(0, cash)), others: s.courses.filter { $0.id != c.id && $0.cost <= cash }.count)) }
            if let short { Text(short).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            PeopleWideButton(title: "Pay \(cur.amount(c.cost))", disabled: s.outlook == .nothingToGain || short != nil || tooLittle, id: "worker-course-pay") {
                send(c, s, picture: s.courses.firstIndex { $0.id == c.id }.flatMap { picture($0, e, co) }, cur)
            }
        }
    }

    static func shortWords(_ cash: String, others: Int) -> String {
        "You have \(cash). Too little for this course" + (others > 0 ? ", enough for another one." : ".")
    }

    private func warning(_ text: String) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.warning, size: MB.Icon.m, color: MB.loss)
            Text(text).mbText(.name, color: MB.picturePlate).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(MB.Space.card)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.paper))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("worker-course-short")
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

    private func send(_ c: WorkerProfileSummary.Course, _ s: WorkerProfileSummary, picture: MBArtKey?, _ cur: Currency) {
        let cid = companyID, eid = employeeID
        let face: String? = store.engine?.state.people[eid]?.faceKey
        let r: StaffProfile.CourseResult? = store.act { $0.sendOnCourse(companyID: cid, staffID: eid, courseID: c.id) }
        switch r {
        case .done(let msg, _, let poached)?:
            news = CourseNews(course: c.name, result: msg, poached: poached, first: s.firstName, face: face, role: s.roleName,
                              company: s.companyName, pronoun: s.pronoun, cost: cur.amount(c.cost), picture: picture)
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
