import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct PersonReportRead {
    var report: ManagerModel.PersonReport
    var currency: Currency
    var name: String
    var first: String
    var face: String?
    var pronoun: PeoplePronoun

    @MainActor static func of(_ store: GameStore, _ companyID: Int, _ personID: Int) -> PersonReportRead? {
        guard let e = store.engine, let co = e.state.company(companyID), let report = e.personReport(companyID: companyID, personID: personID),
              let person = e.state.people[personID] else { return nil }
        return PersonReportRead(report: report, currency: e.currency(for: co), name: person.name, first: HireWords.first(person.name),
                                face: person.faceKey, pronoun: PeoplePronoun.of(face: person.faceKey, name: person.name))
    }

    static func skillName(_ key: String) -> String {
        switch key {
        case "ops": return "Running things"
        case "people": return "People"
        case "sales": return "Sales"
        case "fin": return "Money"
        case "risk": return "Seeing risks"
        default: return "One day"
        }
    }

    var best: ManagerModel.Estimate? { report.facts.estimates.max { $0.low + $0.high < $1.low + $1.high } }
}

struct PersonReportBody: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var personID: Int
    var promote: () -> Void
    var talk: () -> Void
    var course: (() -> Void)?
    var analyst: () -> Void
    var lead: () -> Void

    static func title(tier: Int?, skill: String, _ p: PeoplePronoun) -> String {
        switch tier {
        case 0?: return "\(p.Subject) is ready for a bigger job"
        case 1?: return "\(p.Subject) could grow into a bigger job"
        case 2?: return "\(p.Subject) does best in the job \(p.subject) has"
        case 3?: return "\(p.Subject) is not ready for a bigger job"
        default: return "\(p.Subject) is \(skill.lowercased()) at \(p.owner) work"
        }
    }

    static func line(tier: Int?, _ p: PeoplePronoun) -> String {
        switch tier {
        case 0?: return "\(p.Subject) is strong in everything, says your data analyst."
        case 1?: return "\(p.Subject) needs your support to get there, says your data analyst."
        case 2?: return "Not ready for a bigger one yet, says your data analyst."
        case 3?: return "Results and skills point the other way, says your data analyst."
        default: return "Want to know if \(p.subject) could lead? A data analyst at your head office can tell you."
        }
    }

    static func money(_ value: Double, _ shown: String) -> String { value < 0 ? "Lost \(shown)" : shown }

    var body: some View {
        if let r = PersonReportRead.of(store, companyID, personID) {
            let f: ManagerModel.PersonFacts = r.report.facts
            let skill: String = StandingWords.reputation(f.skill)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    PeopleRoundFace(face: r.face, name: r.name)
                    PeopleHeadline(title: Self.title(tier: f.tier, skill: skill, r.pronoun))
                }
                Text(Self.line(tier: f.tier, r.pronoun)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if f.isManager { results(r) } else { facts(r, skill) }
                button(f.tier)
                rows(r)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("person-report")
        } else {
            Text("There is no report on this person.").mbText(.body, color: MB.inkSoft)
        }
    }

    @ViewBuilder private func button(_ tier: Int?) -> some View {
        switch tier {
        case nil: PeopleWideButton(title: "Find a data analyst", id: "person-report-analyst", action: analyst)
        case 0?, 1?: PeopleWideButton(title: "Talk about a promotion", id: "person-report-promote", action: promote)
        default:
            if let course {
                PeopleWideButton(title: "Send on a course", id: "person-report-course", action: course)
            } else {
                PeopleWideButton(title: "Talk", id: "person-report-talk", action: talk)
            }
        }
    }

    private func facts(_ r: PersonReportRead, _ skill: String) -> some View {
        let f: ManagerModel.PersonFacts = r.report.facts
        let gain: String = f.gain >= 5 ? "Clearly better" : f.gain > 0.5 ? "A little better" : "No change"
        return PeopleFigures(figures: [
            PeopleFigure(id: "person-report-cost", value: r.currency.amount(f.cost), caption: "\(r.pronoun.subject) costs a month"),
            PeopleFigure(id: "person-report-skill", value: skill, caption: "at \(r.pronoun.owner) work now"),
            PeopleFigure(id: "person-report-gain", value: gain, caption: "since \(r.pronoun.subject) started"),
        ])
    }

    private func results(_ r: PersonReportRead) -> some View {
        let f: ManagerModel.PersonFacts = r.report.facts
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Before \(r.first), and now").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            change("Sales a month", f.salesBefore, f.salesNow, r.currency, profit: false)
            change("Profit a month", f.profitBefore, f.profitNow, r.currency, profit: true)
        }
    }

    private func change(_ title: String, _ before: Double?, _ now: Double?, _ cur: Currency, profit: Bool) -> some View {
        func words(_ v: Double?) -> String { v.map { Self.money($0, cur.amount(abs($0))) } ?? "No full month yet" }
        let tint: Color = !profit ? MB.ink : (now ?? 0) < 0 ? MB.loss : MB.gain
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.body, color: MB.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(words(before)).mbText(.body, color: profit && (before ?? 0) < 0 ? MB.loss : MB.inkSoft)
                MBIconView(.arrowRight, size: MB.Icon.s, color: MB.inkSoft)
                Text(words(now)).mbText(.cardFigure, color: tint).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func rows(_ r: PersonReportRead) -> some View {
        let f: ManagerModel.PersonFacts = r.report.facts
        return MBRowStack(inset: 0) {
            if !f.isManager {
                MBRow(title: "Written warnings") { Text(f.warnings == 0 ? "None" : "\(f.warnings)").mbText(.caption, color: MB.inkSoft) }
                MBRow(title: "Late these 3 months") { Text(f.late == 0 ? "Never" : f.late.countText("time")).mbText(.caption, color: MB.inkSoft) }
            }
            if let best = r.best {
                PeopleLink(icon: .team, title: f.isManager ? "How well \(r.pronoun.subject) leads" : "How well \(r.pronoun.subject) could lead",
                           value: "Best: " + PersonReportRead.skillName(best.id).lowercased(), id: "person-report-lead", action: lead)
            } else if f.isManager {
                PersonNowRows(report: f)
            }
        }
    }
}

struct PersonNowRows: View {
    var report: ManagerModel.PersonFacts

    var body: some View {
        VStack(spacing: 0) {
            MBRow(title: "Customer rating") { Text(NumberStyle.home.number(report.rating, decimals: 1)).mbText(.caption, color: MB.inkSoft) }
            MBRow(title: "Staff mood") { Text(report.staffMood).mbText(.caption, color: MB.inkSoft) }
            MBRow(title: "Staff") { Text(report.staff.countText("person", plural: "people")).mbText(.caption, color: MB.inkSoft) }
        }
    }
}

struct PersonLeadBody: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var personID: Int

    var body: some View {
        if let r = PersonReportRead.of(store, companyID, personID), let best = r.best {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    PeopleRoundFace(face: r.face, name: r.name)
                    PeopleHeadline(title: "\(r.pronoun.Subject) is best at \(PersonReportRead.skillName(best.id).lowercased())")
                }
                Text("Your data analyst made a guess for each, from 0 (worst) to 100 (best).").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(r.report.facts.estimates.sorted { $0.low + $0.high > $1.low + $1.high }) { bar($0, MB.brass) }
                if let potential = r.report.facts.potential {
                    MBHairline()
                    Text("The best \(r.pronoun.subject) can become").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                    bar(potential, MB.gain)
                }
                if r.report.facts.isManager {
                    Text("What it gives you now").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                    now(r)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("There is no report on this person.").mbText(.body, color: MB.inkSoft)
        }
    }

    private func now(_ r: PersonReportRead) -> some View {
        let f: ManagerModel.PersonFacts = r.report.facts
        return PeopleFigures(figures: [
            PeopleFigure(id: "person-lead-rating", value: NumberStyle.home.number(f.rating, decimals: 1) + " of 5", caption: "customer rating"),
            PeopleFigure(id: "person-lead-mood", value: f.staffMood, caption: "staff mood"),
            PeopleFigure(id: "person-lead-team", value: f.staff.countText("person", plural: "people"), caption: "on \(r.pronoun.owner) team"),
        ])
    }

    private func bar(_ e: ManagerModel.Estimate, _ tint: Color) -> some View {
        let middle: Double = (e.low + e.high) / 2
        let word: String = Words.level(middle, scale: .quality)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(PersonReportRead.skillName(e.id)).mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(word.prefix(1).uppercased() + word.dropFirst()).mbText(.name)
                Text("\(Int(e.low)) to \(Int(e.high))").mbText(.caption, color: MB.inkSoft)
            }
            MBProgressBar(fraction: middle / 100, tint: tint, height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}
