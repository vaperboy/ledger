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
    var staffFlat: String? = nil
    var flatPercent = 0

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
        if worker {
            t.staffFlat = staffFlat
            t.flatPercent = flatPercent
        }
        return t
    }

}

struct HireLine: Identifiable, Equatable {
    let id = UUID()
    var mine: Bool
    var text: String
}

enum HireWords {
    static let otherJob = "Another job"
    static let otherJobHint = "Type the job, like gardener"
    static func hourly(_ v: Double, _ cur: Currency) -> String {
        let local: Double = v / cur.rate
        if local >= 100 { return cur.amount(v) }
        let sy: String = cur.country.currencySymbol
        let number: String = NumberStyle.home.number(local, decimals: 2)
        return MBMoneyFormat.placed(number, symbol: sy)
    }

    static func first(_ name: String) -> String { name.split(separator: " ").first.map(String.init) ?? name }

    static func hoursNumber(_ h: Double) -> String { String(format: "%g", (h * 10).rounded() / 10) }

    static func hours(_ h: Double) -> String { hoursNumber(h) + " hours a week" }

    static func tenure(_ weeks: Int) -> String {
        if weeks <= 0 { return "started this week" }
        return weeks >= 52 ? (Double(weeks) / 52).oneDecimal + " years here" : "\(weeksText(weeks)) here"
    }

    static func percentText(_ p: Double) -> String { Figures.percentPoints(p, decimals: 1) }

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

    private func yearsText(_ y: Double) -> String { String(format: "%g", (y * 10).rounded() / 10) + (y == 1 ? " year" : " years") }

    var body: some View {
        let years: Double? = person.value("claimExp").isNull ? nil : person.num("claimExp")
        let spoken: String = person.name + ", asks " + currency.compact(ask) + " a month, " + rateWord + (years.map { ", " + yearsText($0) } ?? "")
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBPortrait(face: person.faceKey.map { MBArtKey.face($0) }, name: person.name, mood: nil, size: .s, label: person.name, ring: .none)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(person.name).mbText(.name).lineLimit(1)
                    Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(currency.compact(ask) + " a month \u{00B7} " + rateWord).mbText(.caption, color: MB.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.xs)
                Button("Hire") { openHire?(request) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .mbFixedUnlessLarge()
                    .accessibilityIdentifier("hire-talk-terms")
            }
            extra()
        }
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
                MBEmptyState.nothingYet(title: emptyText)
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
