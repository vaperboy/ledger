import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct HireRequest: Identifiable {
    let id = UUID()
    var post: HirePost
    var companyID: Int?
    var chainID: Int? = nil
    var city: String? = nil
    var personID: Int
    var roleTitle: String
    var joinsInPlace: Bool = false
    var onHired: () -> Void = {}
}

extension HireRequest: Hashable {
    static func == (a: HireRequest, b: HireRequest) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct HireDraft: Equatable {
    enum Kind: String, Hashable { case permanent, seasonal, temporary }
    enum Pay: String, Hashable { case usual, hour, fix }
    enum Plan: String, Hashable, CaseIterable {
        case salary = "Salary", mix = "Salary and commission", com = "Commission only"
        var id: String? { self == .salary ? nil : self == .mix ? "mix" : "com" }
    }

    var kind = Kind.permanent
    var percent = 100.0
    var weeks = 26
    var seasonIDs: Set<String> = []
    var seasonCount = 0
    var pay = Pay.usual
    var plan = Plan.salary
    var rate = 0.0
    var ownCar = false
    var bonusPlan: String? = nil
    var expenses: Set<String> = []
    var promises: [StaffPromises.Draft] = []
    var expectations: Set<String> = []

    func seasonMonths(busy: [Int]) -> [Int] {
        let chosen: [Int] = StaffTalks.seasons.filter { seasonIDs.contains($0.id) }.flatMap { $0.months }
        if !chosen.isEmpty { return Array(Set(chosen)).sorted() }
        return busy.isEmpty ? [6, 7, 8] : busy
    }

    func terms(worker: Bool, sells: Bool, busy: [Int]) -> Hiring.Terms {
        var t = Hiring.Terms()
        if worker {
            t.percent = percent
            if kind == .seasonal { t.seasonMonths = seasonMonths(busy: busy); t.seasonCount = seasonCount }
            if kind == .temporary { t.fixedTermWeeks = weeks }
            if pay == .hour { t.basis = "hour" } else if pay == .fix { t.basis = "fix" }
            if sells, let planID = plan.id { t.payPlan = planID; t.commissionRate = rate }
            t.ownCar = ownCar
            t.bonusPlan = bonusPlan
            t.expenseItems = expenses.sorted()
        }
        t.promises = promises
        t.expectations = expectations.sorted()
        return t
    }

    func isCommissionOnly(sells: Bool) -> Bool { sells && plan == .com }
}

struct HireLine: Identifiable, Equatable {
    let id = UUID()
    var mine: Bool
    var text: String
}

enum HireWords {
    static func hourly(_ v: Double, _ cur: Currency) -> String {
        let local: Double = v / cur.rate
        if local >= 100 { return cur.tidyDisplay(v) }
        let sy: String = cur.country.currencySymbol
        let number: String = String(format: "%.2f", local)
        let behind: Bool = (sy.count == 3 && sy.allSatisfy { $0.isUppercase && $0.isASCII }) || sy == "kr" || sy == "z\u{0142}"
        return behind ? number + "\u{00A0}" + sy : sy + number
    }

    static func first(_ name: String) -> String { name.split(separator: " ").first.map(String.init) ?? name }

    static func hours(_ h: Double) -> String { String(format: "%g", (h * 10).rounded() / 10) + " hours a week" }

    static func percentText(_ p: Double) -> String { String(format: "%g", (p * 10).rounded() / 10) + " percent" }

    static func weeksText(_ w: Int) -> String { w == 1 ? "1 week" : "\(w) weeks" }
}

enum HireOutcomeWords {
    static func line(_ o: HireOutcome, name: String, cur: Currency, hourFactor: Double) -> (text: String, tone: String) {
        let first: String = HireWords.first(name)
        switch o {
        case .hired: return ("Deal. \(first) will start straight away.", "good")
        case .countered(let amount, let isFinal):
            let figure: String = HireWords.hourly(amount / hourFactor, cur)
            return (isFinal ? "\(figure) an hour is as low as I will go." : "I would take it for \(figure) an hour.", "n")
        case .refused: return ("That is not a serious offer. Come closer to what the job pays.", "warn")
        case .walkedAway: return ("\(first) has lost patience and taken another job.", "warn")
        case .taken: return ("\(first) has taken another job.", "warn")
        case .termsRefused(let why): return (why, "warn")
        case .blocked(let why): return (why, "warn")
        }
    }
}

struct SpeechBubble: View {
    @Environment(\.outsidePalette) private var P
    var text: String
    var mine: Bool

    var body: some View {
        let big: CGFloat = Theme.Radius.large, small: CGFloat = Theme.Space.xs
        let shape = UnevenRoundedRectangle(topLeadingRadius: big, bottomLeadingRadius: mine ? big : small, bottomTrailingRadius: mine ? small : big, topTrailingRadius: big, style: .continuous)
        HStack(spacing: 0) {
            if mine { Spacer(minLength: 44) }
            Text(text.tidyMoney).textStyle(.body).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.s)
                .background(shape.fill(mine ? P.accentWash : P.surface))
            if !mine { Spacer(minLength: 44) }
        }
    }
}

struct AskOfferCard: View {
    @Environment(\.outsidePalette) private var P
    var label: String
    var figure: String
    var note: String
    var noteTint: Color = Theme.inkSoft
    var outlined = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            Text(label).textStyle(.label)
            Text(figure).textStyle(.title).lineLimit(1).minimumScaleFactor(0.7)
            Text(note.tidyText).textStyle(.caption, tint: noteTint).lineLimit(2)
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous).fill(outlined ? P.accentWash : P.surface))
    }
}

struct CandidateGauges: Equatable, Sendable {
    var claims: Double
    var years: Double?

    static func of(_ p: Person) -> CandidateGauges {
        CandidateGauges(claims: min(1, max(0, p.claimedSkill / 100)), years: p.value("claimExp").isNull ? nil : p.num("claimExp"))
    }
}

struct CandidateHireRow<Extra: View>: View {
    @Environment(\.openHire) private var openHire
    var person: Person
    var currency: Currency
    var subtitle: String
    var market: Double
    var request: HireRequest
    var roleKey: String = "candidate"
    @ViewBuilder var extra: () -> Extra

    private var ask: Double { person.value("ask").isNull ? market : person.num("ask") }

    private var rateWord: String {
        let r: Double = market > 0 ? ask / market : 1
        if r < 0.95 { return "below the rate" }
        if r <= 1.05 { return "about the rate" }
        if r <= 1.2 { return "a bit above" }
        return "well above"
    }

    private func claimWord(_ v: Double) -> String {
        if v >= 0.7 { return "highly capable" }
        if v >= 0.5 { return "capable" }
        if v >= 0.3 { return "learning" }
        return "beginner"
    }

    private func yearsText(_ y: Double) -> String { String(format: "%g", (y * 10).rounded() / 10) + (y == 1 ? " year" : " years") }

    var body: some View {
        let gauges: CandidateGauges = CandidateGauges.of(person)
        let claim: String = claimWord(gauges.claims)
        let spoken: String = person.name + ", asks " + currency.tidyShort(ask) + " a month, " + rateWord + ", CV claims " + claim + (gauges.years.map { ", " + yearsText($0) } ?? "")
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBPortrait(face: person.faceKey.map { MBArtKey.face($0) }, name: person.name, mood: nil, size: .m, label: person.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(person.name).mbText(.name)
                    Text(subtitle).mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    MBMoney(amount: ask, currency: currency, role: .cardFigure, kind: .cost)
                    Text("asks a month").mbText(.micro)
                    Text(rateWord).mbText(.micro)
                }
            }
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBRingGauge(value: gauges.claims, label: "CV claims", tone: .brass, size: .s28)
                Text(claim).mbText(.caption)
                if let y = gauges.years {
                    MBRingGauge(value: min(1, y / 10), label: "Experience", tone: .brass, size: .s28)
                    Text(yearsText(y)).mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                Button("Talk terms") { openHire?(request) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("hire-talk-terms")
            }
            extra()
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }
}

extension CandidateHireRow where Extra == EmptyView {
    init(person: Person, currency: Currency, subtitle: String, market: Double, request: HireRequest, roleKey: String = "candidate") {
        self.init(person: person, currency: currency, subtitle: subtitle, market: market, request: request, roleKey: roleKey, extra: { EmptyView() })
    }
}

private struct OpenHireKey: EnvironmentKey {
    static let defaultValue: ((HireRequest) -> Void)? = nil
}

extension EnvironmentValues {
    var openHire: ((HireRequest) -> Void)? {
        get { self[OpenHireKey.self] }
        set { self[OpenHireKey.self] = newValue }
    }
}

struct CandidateHireList<Row: View>: View {
    @Environment(GameStore.self) var store
    @Environment(\.openHire) private var outer
    @State private var showAll = false
    var people: [Person]
    var title = "Candidates"
    var emptyText: String
    @ViewBuilder var row: (Person) -> Row

    var body: some View {
        let shown: [Person] = showAll ? people : Array(people.prefix(4))
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text(title).mbText(.cardTitle)
                Spacer()
                if !people.isEmpty { Text("\(people.count)").mbText(.caption) }
            }
            if people.isEmpty {
                MBEmptyState(drawing: .nothingYet, title: emptyText)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { n, p in
                row(p).mbStagger(n)
            }
            if people.count > shown.count {
                Button("Show \(people.count - shown.count) more") { showAll = true }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        }
        .environment(\.openHire, outer ?? { r in store.push(.hireTalk(r)) })
    }
}

enum CandidateClaims {
    static func line(_ engine: GameEngine, _ p: Person, extra: String = "") -> String {
        var parts: [String] = ["Age \(p.age)"]
        let years: Double? = engine.claimedExperienceYears(personID: p.id)
        parts.append(GameEngine.cvImpression(claimed: p.claimedSkill, experience: years))
        if !extra.isEmpty { parts.append(extra) }
        return parts.joined(separator: " \u{00B7} ")
    }
}

struct HireChip: View {
    var title: String
    var on: Bool
    var action: () -> Void

    var body: some View {
        MBChip(title: title, icon: nil, isSelected: on, action: action)
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
    }
}
