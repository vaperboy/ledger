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
}

struct ApplicantCard: View {
    var a: ApplicantCardSummary
    var currency: Currency
    var open: Bool
    var onToggle: () -> Void
    var onTrial: () -> Void
    var onTalk: () -> Void

    private var experienceWords: String {
        guard let y = a.experienceYears else { return "no experience given" }
        let n = Int(saturating: y.rounded())
        return "\(n) \(n == 1 ? "year" : "years")"
    }

    private var rateWord: String {
        guard a.market > 0 else { return "going rate" }
        let ratio: Double = a.ask / a.market
        if ratio < 0.95 { return "below the rate" }
        if ratio <= 1.05 { return "about the rate" }
        if ratio <= 1.2 { return "a bit above" }
        return "well above"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                MBPortrait(face: a.face.map { MBArtKey.face($0) }, name: a.name, mood: nil, size: .s, label: a.name, ring: .none)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    HStack(spacing: MB.Space.s) {
                        Text(a.name).mbText(.name).lineLimit(1)
                        if !a.trialLines.isEmpty { MBStatusPill(text: "Trial seen", state: .ok) }
                    }
                    Text("\(a.age) \u{00B7} \(a.roleName) \u{00B7} \(experienceWords)").mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(currency.compact(a.ask) + " a month \u{00B7} " + rateWord).mbText(.caption, color: MB.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                }
                .contentShape(Rectangle())
                .onTapGesture { onToggle() }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(open ? "Hide the CV of \(a.name)" : "Show the CV and the trial week of \(a.name)")
                Spacer(minLength: MB.Space.xs)
                Button("Hire") { onTalk() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: false))
                    .fixedSize()
                    .accessibilityIdentifier("hire-talk-terms")
            }
            if open { details.transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(.vertical, MB.Space.s)
        .padding(.horizontal, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .animation(MBMotion.enter, value: open)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hire-applicant-\(a.id)")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: "CV") { Text(a.cvImpression).mbText(.caption, color: MB.inkSoft) }
            MBRow(title: "Seems") { Text(a.seems).mbText(.caption, color: MB.inkSoft) }
            if !a.resume.isEmpty {
                Text("\u{201C}\(a.resume)\u{201D}").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Text(a.referencesChecked ? "References checked." : "References not checked.").mbText(.caption)
            ForEach(a.trialLines, id: \.self) { (line: String) in
                HStack(alignment: .top, spacing: MB.Space.s) {
                    MBIconView(.check, size: MB.Icon.s, color: MB.gain)
                    Text(line).mbText(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
            if a.trialLines.isEmpty {
                Button("Trial week \u{00B7} \(currency.compact(a.trialCost))") { onTrial() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: false))
            }
        }
    }
}

@MainActor
enum ApplicantTrial {
    static func ask(_ store: GameStore, _ a: ApplicantCardSummary, companyID: Int, _ cur: Currency) -> PendingAction {
        let cost: Double = a.trialCost
        let pid = a.id
        return PendingAction(
            title: "Pay for a trial week with \(a.name)?",
            message: "Cost: \(cur.compact(cost)) paid now, whatever you decide. Benefit: you see how their work really goes. Risk: one week shows only part of the picture, and they may take another job. It does not hire them.",
            button: "Pay \(cur.compact(cost))", amount: cost, currency: cur, tone: .info, icon: "calendar") {
                if let seen = store.act({ $0.startTrialWeek(personID: pid, companyID: companyID) }) ?? nil {
                    store.show(seen.first?.text ?? "The trial week is done.", tone: "n")
                } else {
                    store.show("Could not arrange a trial week: it was done already, or the company needs \(cur.compact(cost)) in cash.", tone: "warn")
                }
            }
    }
}
