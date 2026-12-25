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
}

struct ApplicantPerson: View {
    var people: [ApplicantCardSummary]
    var a: ApplicantCardSummary
    var currency: Currency
    var open: Bool
    var onPick: (Int) -> Void
    var onToggle: () -> Void
    var onTrial: () -> Void
    var onTalk: () -> Void

    private var experienceWords: String {
        guard let y = a.experienceYears else { return "Not given" }
        let n = Int(saturating: y.rounded())
        return "\(n) \(n == 1 ? "year" : "years")"
    }

    private var firstName: String { a.name.split(separator: " ").first.map(String.init) ?? a.name }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let face = a.face {
                PersonCutout(key: .face(face), name: a.name)
            } else {
                MBPortrait(face: nil, name: a.name, mood: nil, size: .hero, label: a.name, ring: .none)
                    .frame(maxWidth: .infinity)
            }
            if people.count > 1 { strip }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(a.name).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text("\(a.roleName), \(a.age)").mbText(.caption, color: MB.inkSoft)
                if !a.resume.isEmpty {
                    Text("\u{201C}\(a.resume)\u{201D}").mbText(.body).fixedSize(horizontal: false, vertical: true)
                }
                if !a.trialLines.isEmpty { MBStatusPill(text: "Trial seen", state: .ok) }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.xl) { figures }
                VStack(alignment: .leading, spacing: MB.Space.m) { figures }
            }
            Button("Talk to \(firstName)") { onTalk() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .coachAnchor(.hireApplicant)
                .accessibilityIdentifier("hire-talk-terms")
            Button(open ? "Hide the CV" : "CV and trial week") { onToggle() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("hire-cv-\(a.id)")
            if open { details.transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(MBMotion.enter, value: open)
        .animation(MBMotion.fade, value: a.id)
        .accessibilityElement(children: .contain)
    }

    private var strip: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: MB.Space.s) {
                ForEach(people) { (p: ApplicantCardSummary) in
                    Button { MBHaptics.play(.select); onPick(p.id) } label: {
                        MBPortrait(face: p.face.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
                            .overlay { Circle().strokeBorder(p.id == a.id ? MB.ink : Color.clear, lineWidth: 2) }
                            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(p.id == a.id ? .isSelected : [])
                    .accessibilityIdentifier("hire-applicant-\(p.id)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(height: MBPortrait.Size.m.rawValue + MB.Space.s)
    }

    @ViewBuilder private var figures: some View {
        figure(currency.compact(a.ask), a.market > 0 ? "a month, city \(currency.compact(a.market))" : "a month")
        figure(experienceWords, "experience")
        figure(a.referencesChecked ? "Checked" : "Unchecked", "references")
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.rowFigure)
            Text(label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: "CV") { Text(a.cvImpression).mbText(.caption, color: MB.inkSoft) }
            MBRow(title: "Seems") { Text(a.seems).mbText(.caption, color: MB.inkSoft) }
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
                    store.show("Could not arrange a trial week: it was done already, or you need \(cur.compact(cost)) in cash.", tone: "warn")
                }
            }
    }
}
