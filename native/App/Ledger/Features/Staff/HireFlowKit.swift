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

struct HireHourChart: View {
    var hours: CustomerHours
    var extra = 0
    @Environment(\.mbAccent) private var accent

    private static let height: CGFloat = 150

    private var open: [Int] { Array(hours.openFrom..<max(hours.openFrom + 1, hours.openTo)) }

    static func bars(_ hours: CustomerHours, extra: Int) -> (served: [Int], lost: [Int]) {
        let away: Int = hours.turnedAway ?? 0
        let now: [Int] = hours.spread(away)
        let left: [Int] = hours.spread(away - min(away, max(0, extra)))
        let served: [Int] = hours.lastDay.indices.map { (h: Int) -> Int in hours.lastDay[h] + max(0, now[h] - left[h]) }
        return (served, left)
    }

    private var note: String {
        let day: String = CompanyHourWords.title(hours.daysAgo)
        return hours.soldOut > 0 ? day + ". " + CompanyHourWords.soldOut(hours.soldOut) + "." : day
    }

    var body: some View {
        let bars: (served: [Int], lost: [Int]) = Self.bars(hours, extra: extra)
        let before: (served: [Int], lost: [Int]) = Self.bars(hours, extra: 0)
        let top: Int = max(1, before.served.indices.map { before.served[$0] + before.lost[$0] }.max() ?? 1)
        let step: Int = open.count > 14 ? 6 : 3
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .bottom, spacing: MB.Space.xxs) {
                ForEach(open, id: \.self) { (h: Int) in
                    VStack(spacing: MB.Space.xxs) {
                        if bars.lost[h] > 0 { piece(bars.lost[h], of: top, MB.loss) }
                        piece(bars.served[h], of: top, accent.color)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: Self.height + MB.Space.xxs, alignment: .bottom)
            .animation(MBMotion.enter, value: extra)
            HStack(spacing: MB.Space.xxs) {
                ForEach(open, id: \.self) { (h: Int) in
                    Color.clear.frame(height: MB.Space.l).frame(maxWidth: .infinity)
                        .overlay { if (h - hours.openFrom) % step == 0 { Text("\(h)").mbText(.caption, color: MB.inkSoft).lineLimit(1).fixedSize() } }
                }
            }
            Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CompanyHourWords.title(hours.daysAgo) + ": \(hours.served). " + CompanyHourWords.line(hours))
        .accessibilityIdentifier("hire-hours")
    }

    private func piece(_ value: Int, of top: Int, _ colour: Color) -> some View {
        RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
            .fill(colour)
            .frame(height: max(2, Self.height * CGFloat(value) / CGFloat(top)))
    }
}

struct HireTalked {
    var personID: Int
    var name: String
    var face: String?
    var before: GameState
}

struct HirePayoffSummary: ScreenSummary {
    struct Shift: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var face: String?
        var from: Int
        var to: Int
    }

    var shifts: [Shift]
    var openFrom: Int
    var openTo: Int
    var effect: HireEffect
    var trialWeeks: Int?
    var start: String?

    static func make(_ e: GameEngine, companyID: Int, personID: Int, before: GameState) -> HirePayoffSummary {
        let hours: CustomerHours? = e.customerHours(companyID: companyID)
        let shifts: [Shift] = e.crewShifts(companyID: companyID).map { (c: CrewShift) -> Shift in
            Shift(id: c.id, name: HireWords.first(e.state.people[c.id]?.name ?? ""), face: e.state.people[c.id]?.faceKey, from: c.from, to: c.to)
        }
        return HirePayoffSummary(shifts: shifts.filter { $0.id == personID } + shifts.filter { $0.id != personID },
                                 openFrom: hours?.openFrom ?? shifts.map(\.from).min() ?? 0, openTo: hours?.openTo ?? shifts.map(\.to).max() ?? 24,
                                 effect: e.hireEffect(companyID: companyID, before: before),
                                 trialWeeks: e.unfairClaimAfterWeeks(companyID: companyID),
                                 start: HireStart.line(e, companyID: companyID, personID: personID))
    }
}

struct HirePayoff: View {
    @Environment(GameStore.self) private var store
    var companyID: Int
    var talked: HireTalked
    var currency: Currency

    private static let rows: Int = 5
    private static let nameWidth: CGFloat = 80

    static func figures(_ effect: HireEffect, trialWeeks: Int?, currency: Currency) -> [PeopleFigure] {
        var out: [PeopleFigure] = []
        if let was = effect.gaveUp, was > 0 {
            if let now = effect.stillGiveUp {
                out.append(PeopleFigure(id: "hire-payoff-gave-up", value: "\(now)", caption: "should give up a day, was \(was)"))
            } else {
                out.append(PeopleFigure(id: "hire-payoff-gave-up", value: "\(was)", caption: "gave up before"))
            }
        }
        if let profit = effect.profitADay {
            let sign: String = profit > 0 ? "+" : ""
            out.append(PeopleFigure(id: "hire-payoff-profit", value: sign + currency.amount(profit), caption: "profit a day, expected"))
        }
        if let weeks = trialWeeks, weeks > 0 {
            out.append(PeopleFigure(id: "hire-payoff-trial", value: HireWords.weeksText(weeks), caption: "trial"))
        }
        return out
    }

    var body: some View {
        if let s = store.summary("hire.after.\(companyID).\(talked.personID)", { (e: GameEngine) -> HirePayoffSummary in
            HirePayoffSummary.make(e, companyID: companyID, personID: talked.personID, before: talked.before)
        }) {
            let figures: [PeopleFigure] = Self.figures(s.effect, trialWeeks: s.trialWeeks, currency: currency)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text(HireWords.first(talked.name) + " starts today")
                    .mbText(.pageTitle).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("hire-payoff")
                team(s)
                if !s.shifts.isEmpty { shifts(s) }
                if !figures.isEmpty { PeopleFigures(figures: figures) }
                if let start = s.start { Text(start).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    private func team(_ s: HirePayoffSummary) -> some View {
        let others: [HirePayoffSummary.Shift] = Array(s.shifts.filter { $0.id != talked.personID && $0.face != nil }.prefix(2))
        return ZStack(alignment: .bottom) {
            ForEach(Array(others.enumerated()), id: \.element.id) { (n: Int, o: HirePayoffSummary.Shift) in
                PeopleCutout(face: o.face, name: o.name, height: 200)
                    .frame(width: 160)
                    .offset(x: n == 0 ? -100 : 100)
            }
            PeopleCutout(face: talked.face, name: talked.name, height: 260)
                .frame(width: 210)
        }
        .frame(maxWidth: .infinity)
    }

    private func shifts(_ s: HirePayoffSummary) -> some View {
        let span: CGFloat = CGFloat(max(1, s.openTo - s.openFrom))
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(s.shifts.prefix(Self.rows)) { (c: HirePayoffSummary.Shift) in
                HStack(spacing: MB.Space.s) {
                    Text(c.name).mbText(.name).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: Self.nameWidth, alignment: .leading)
                    GeometryReader { (g: GeometryProxy) in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous).fill(MBInk(MB.well))
                            RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
                                .fill(MB.ink.opacity(c.id == talked.personID ? 1 : 0.4))
                                .frame(width: g.size.width * CGFloat(c.to - c.from) / span)
                                .offset(x: g.size.width * CGFloat(c.from - s.openFrom) / span)
                        }
                    }
                    .frame(height: MB.Space.xl)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(c.name): \(CompanyHourWords.clock(c.from)) to \(CompanyHourWords.clock(c.to))")
            }
            HStack {
                Text("\(s.openFrom)")
                Spacer()
                Text("\((s.openFrom + s.openTo) / 2)")
                Spacer()
                Text("\(s.openTo)")
            }
            .mbText(.caption, color: MB.inkSoft)
            .padding(.leading, Self.nameWidth + MB.Space.s)
            if s.shifts.count > Self.rows {
                Text("and \(s.shifts.count - Self.rows) more").mbText(.caption, color: MB.inkSoft)
            }
        }
    }
}
