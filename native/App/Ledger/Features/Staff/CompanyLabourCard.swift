import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

enum PayRulesWords {
    static func headline(hasMinimum: Bool, below: Int, hasStaff: Bool) -> String {
        if !hasMinimum { return "This country has no least pay" }
        if below > 0 { return below == 1 ? "1 person gets less than the least pay" : "\(below) people get less than the least pay" }
        return hasStaff ? "You follow the pay rules" : "These are the pay rules"
    }

    static func line(hasMinimum: Bool, below: Int, hasStaff: Bool) -> String {
        if !hasMinimum { return "You and the worker agree on the pay." }
        if below > 0 { return "Their pay goes up to it next week." }
        return hasStaff ? "Nobody here gets less than the least pay." : ""
    }

    static func minimum(statutory: Bool, country: String) -> String {
        let start = "a month is the least pay for a full week."
        if statutory { return start + " It is the law." }
        return start + " Workers and companies in \(country) agreed on it. If you offer less, the offer is raised to this."
    }
}

struct PayRulesPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            content(e, co)
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let currency: Currency = e.currency(for: co)
        let rules = LabourRules(country: currency.country)
        let check: LeastPayCheck = e.leastPayCheck(companyID: companyID)
        let hasStaff: Bool = check.lowest != nil
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleHeadline(title: PayRulesWords.headline(hasMinimum: rules.hasMinimum, below: check.below, hasStaff: hasStaff),
                           line: PayRulesWords.line(hasMinimum: rules.hasMinimum, below: check.below, hasStaff: hasStaff))
            big(rules, currency, check)
            PeopleFigures(figures: facts(rules))
            VStack(spacing: 0) {
                if let lowest = check.lowest {
                    MBHairline()
                    lowestRow(e, lowest, currency)
                }
                let extra = rules.extraHours()
                let leave = rules.lettingGo(currency: currency)
                let goodbye = rules.goodbyeMoney()
                let ill = rules.illness(currency: currency)
                rule("Extra hours", extra.detail, extra.value)
                rule("When you let someone go", leave.detail, leave.value)
                rule("Goodbye money on top", goodbye.detail, goodbye.value)
                rule("When someone is ill", ill.detail, ill.value)
                MBHairline()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("business-rules")
    }

    @ViewBuilder private func big(_ rules: LabourRules, _ currency: Currency, _ check: LeastPayCheck) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let minimum = check.fullWeek {
                HStack(spacing: MB.Space.l) {
                    Text(currency.country.flag).mbText(.pageFigure).accessibilityLabel(currency.country.name)
                    Text(currency.amount(minimum)).mbText(.pageFigure).lineLimit(1).minimumScaleFactor(0.5)
                }
                Text(PayRulesWords.minimum(statutory: rules.statutory, country: currency.country.name))
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("\(LabourRules.number(rules.stdHours)) h").mbText(.pageFigure)
                Text("is a full week.").mbText(.body, color: MB.inkSoft)
            }
        }
    }

    private func facts(_ rules: LabourRules) -> [PeopleFigure] {
        var out: [PeopleFigure] = []
        if rules.hasMinimum { out.append(PeopleFigure(id: "rules-week", value: "\(LabourRules.number(rules.stdHours)) h", caption: "a full week")) }
        out.append(PeopleFigure(id: "rules-leave", value: "\(LabourRules.number(rules.leaveDays)) days",
                                caption: rules.leaveDays > 0 ? "off with pay,\nevery year" : "off with pay"))
        out.append(PeopleFigure(id: "rules-trial", value: rules.atWill || rules.probationWeeks <= 0 ? "None" : "\(LabourRules.number(rules.probationWeeks)) weeks",
                                caption: "trial time"))
        return out
    }

    private func lowestRow(_ e: GameEngine, _ lowest: LeastPayCheck.Lowest, _ currency: Currency) -> some View {
        let person = e.state.people[lowest.id]
        let role: String = lowest.isManager ? "manager" : (e.workerProfile(companyID: companyID, employeeID: lowest.id)?.roleName ?? roleLabel(lowest.role)).lowercased()
        let name: String = person?.name ?? roleLabel(lowest.role)
        let gap: String = lowest.above >= 0 ? "\(currency.amount(lowest.above)) above" : "\(currency.amount(-lowest.above)) below"
        return HStack(spacing: MB.Space.m) {
            MBPortrait(face: person?.faceKey.map { MBArtKey.face($0) }, name: name, mood: nil, size: .m, label: name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Lowest pay in your team").mbText(.name).fixedSize(horizontal: false, vertical: true)
                Text("\(name), \(role)").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text(currency.amount(lowest.pay)).mbText(.rowFigure).lineLimit(1).minimumScaleFactor(0.7)
                Text(gap).mbText(.caption, color: lowest.above >= 0 ? MB.inkSoft : MB.caution)
            }
        }
        .padding(.vertical, MB.Space.m)
        .accessibilityElement(children: .combine)
    }

    private func rule(_ title: String, _ detail: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name)
                    if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.rowFigure).multilineTextAlignment(.trailing)
            }
            .padding(.vertical, MB.Space.m)
            .accessibilityElement(children: .combine)
        }
    }
}
