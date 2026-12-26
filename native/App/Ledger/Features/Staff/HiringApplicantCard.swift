import SwiftUI
import Employees
import GameCore
import Countries
import Businesses
import Simulation

struct ApplicantCardSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var name: String
    var age: Int
    var role: String
    var roleName: String
    var face: String?
    var cvImpression: String
    var seems: String
    var resume: String
    var referencesChecked: Bool
    var trialLines: [String]
    var ask: Double
    var market: Double
    var experienceYears: Double?
    var trialCost: Double
    var order: Int
    var stars: Int = 0
    var minutes: Int? = nil

    var experienceWords: String {
        guard let y = experienceYears else { return "Not given" }
        let n = Int(saturating: y.rounded())
        return "\(n) \(n == 1 ? "year" : "years")"
    }

    func face(_ currency: Currency) -> HireFace {
        var figures: [PeopleFigure] = [PeopleFigure(id: "hire-figure-ask", value: currency.amount(ask),
                                                    caption: market > 0 ? "a month, average is \(currency.amount(market))" : "a month")]
        if stars > 0 { figures.append(PeopleFigure(id: "hire-figure-skill", value: "\(stars) of \(StaffProfile.topStars)", caption: "skill")) }
        figures.append(PeopleFigure(id: "hire-figure-start", value: "Today", caption: "can start"))
        let said: String = resume.isEmpty ? "\(roleName)." : resume
        return HireFace(id: id, name: name, face: self.face, line: "Aged \(age). \(said)", figures: figures)
    }
}

struct ApplicantCheck: View {
    var a: ApplicantCardSummary
    var currency: Currency
    var waiting: Bool
    var onTrial: () -> Void
    var onWait: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.m) {
                PeopleRoundFace(face: a.face, name: a.name)
                PeopleHeadline(title: a.name, line: "\(a.roleName), \(a.age)")
            }
            MBRowStack(inset: 0) {
                MBRow(title: "CV") { Text(a.cvImpression).mbText(.caption, color: MB.inkSoft) }
                MBRow(title: "Seems") { Text(a.seems).mbText(.caption, color: MB.inkSoft) }
                MBRow(title: "Experience") { Text(a.experienceWords).mbText(.caption, color: MB.inkSoft) }
                MBRow(title: "References") { Text(a.referencesChecked ? "Checked" : "Not checked").mbText(.caption, color: MB.inkSoft) }
                if let minutes = a.minutes {
                    MBRow(title: "Travel") { Text("\(minutes) min away").mbText(.caption, color: MB.inkSoft) }
                }
            }
            ForEach(a.trialLines, id: \.self) { (line: String) in
                PeopleReason(text: line, good: true)
            }
            if a.trialLines.isEmpty {
                PeopleWideButton(title: "Trial week \u{00B7} \(currency.amount(a.trialCost))", primary: false, id: "hire-cv-\(a.id)", action: onTrial)
            }
            PeopleWideButton(title: waiting ? "Asked to wait" : "Wait a week", primary: false, disabled: waiting, id: "hire-wait-week", action: onWait)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
enum ApplicantTrial {
    static func ask(_ store: GameStore, _ a: ApplicantCardSummary, companyID: Int, _ cur: Currency) -> PendingAction {
        let cost: Double = a.trialCost
        let pid = a.id
        return PendingAction(
            title: "Pay for a trial week with \(a.name)?",
            message: "Cost: \(cur.amount(cost)) paid now, whatever you decide. Benefit: you see how the work really goes. Risk: one week shows only part of the picture, and \(a.name) may take another job. It does not hire them.",
            button: "Pay \(cur.amount(cost))", amount: cost, currency: cur, tone: .info, icon: "calendar") {
                if let seen = store.act({ $0.startTrialWeek(personID: pid, companyID: companyID) }) ?? nil {
                    store.show(seen.first?.text ?? "The trial week is done.", tone: "n")
                } else {
                    store.show("Could not arrange a trial week: it was done already, or you need \(cur.amount(cost)) in cash.", tone: "warn")
                }
            }
    }
}
